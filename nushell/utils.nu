# Copyright (c) 2026 Sławomir Laskowski
# SPDX-License-Identifier: MIT

source ~/.config/nushell/boot.nu
source ~/.config/nushell/git.nu

def --wrapped open [...args] {
  ^open ...$args
}

let $dw = ("~/Downloads" | path expand)

alias opn = %open
alias k = kubectl
alias sel = move --first
alias "http post" = http post --content-type application/json
alias "gt" = get -o

$env.config.table.mode = "light"
$env.DOCKER_BUILDKIT_PROGRESS = "plain"
# $env.OP_BIOMETRIC_UNLOCK_ENABLED = "true"

def in [path, what: closure] {
  do { cd $path; do $what }
}

def get-env [
  name: string,
  default: closure
] {
  if ($env | get -o $name | is-empty) {
    do $default
  } else {
    $env | get $name
  }
}

def color-file [ft: string, code: string] {
  let fl = (in /tmp { mktemp --suffix $".($ft)"})

  $code | save --append $fl

  bat -l $ft --color always $fl
}

def hist [q = ""] {

  mut base = history | where cwd == (pwd)
    | select start_timestamp command
    | rename time cmd
    | where cmd !~ "^hist( |$)"

  if $q == "" {
    $base = $base | last 60
  } else {
    $base = $base | where cmd =~ $q | uniq-by cmd
  }

  $base | update time { $in | into datetime } | update cmd { color-file sh $in }
}

def ls-size [dir] {
  ls ($dir | path expand) | update size { |it| du $it.name | get apparent | get 0 -o | default $it.size }
  nvim --headless '+qa'
    | sort-by size | reverse
    | update name { basename $in }
}

def docker-df [] {
  docker system df | from ssv | update SIZE { $in | into filesize } | sort-by SIZE | reverse
}

def reveal [path] {
  ^open -R $path
}

def rv [path] {
  app Finder
  ^open -R ($path | path expand);
}

def pull [] {
  git pull

  # Fetch changes from remote repository
  git fetch origin $env.MAIN_BRANCH

  # Merge the changes to your local main branch
  git branch -f $env.MAIN_BRANCH $"origin/($env.MAIN_BRANCH)"

  git pull origin $env.MAIN_BRANCH

  git push
}

def branch [] {
  return $"(git rev-parse --abbrev-ref HEAD)"
}

def color --wrapped [colred, ...msg] {
  return $"(ansi $colred)($msg | str join ' ')(ansi reset)"
}

def colorp --wrapped [colred, ...msg] {
  print $"(ansi $colred)($msg | str join ' ')(ansi reset)"
}

def hsl2rgb [hue: number, saturation: number, lightness: number] {
  let h = ((($hue mod 360) + 360) mod 360)
  let s = $saturation / 100
  let l = $lightness / 100
  let chroma = (1 - ((2 * $l - 1) | math abs)) * $s
  let sector = $h / 60
  let x = $chroma * (1 - ((($sector mod 2) - 1) | math abs))

  let base = match ($sector | math floor) {
    0 => [$chroma $x 0]
    1 => [$x $chroma 0]
    2 => [0 $chroma $x]
    3 => [0 $x $chroma]
    4 => [$x 0 $chroma]
    _ => [$chroma 0 $x]
  }

  let offset = $l - $chroma / 2

  {
    r: (($base.0 + $offset) * 255 | math round | into int)
    g: (($base.1 + $offset) * 255 | math round | into int)
    b: (($base.2 + $offset) * 255 | math round | into int)
  }
}

def "color hex2rgb" [color: string] {
  let hex = $color | str replace --regex '^#' ''

  if $hex !~ '^[0-9a-fA-F]{6}$' {
    error make {msg: $"invalid RGB hex color: ($color)"}
  }

  {
    r: ($"0x($hex | str substring 0..<2)" | into int)
    g: ($"0x($hex | str substring 2..<4)" | into int)
    b: ($"0x($hex | str substring 4..<6)" | into int)
  }
}

def "ansi rgb" [color] {
  let text = $in
  let rgb = if ($color | describe) == "string" {
    color hex2rgb $color
  } else {
    $color
  }

  $"(ansi --escape $'38;2;($rgb.r);($rgb.g);($rgb.b)m')($text)(ansi reset)"
}

def colorful [--offset = 0, --seed = "2j"] {
  let value = $in
  let type = $value | describe

  if ($type == "nothing") or ($type == "bool") or ($type | str starts-with "record") {
    return $value
  }

  if ($type == "string") and ($value == "") {
    return $value
  }

  let text = $value | into string
  let digest = $"($text)($seed)" | hash sha256 | str substring 0..7
  let hue = ((($"0x($digest)" | into int) / 255 * 360 + $offset) mod 360)
  let rgb = hsl2rgb $hue 29 62

  $text | ansi rgb $rgb
}

def nb [branch] {
  try {
    git checkout $branch
  } catch {
    git checkout -b $branch
    git push --set-upstream origin $branch
  }
}

def mn [] {
  git checkout $env.MAIN_BRANCH
  git pull
}

def load-dotenv-file [file: string] {
  if not ($file | path exists) {
    return {}
  }

  # open $file | lines
  #   | split column '#'
  #   | get column1
  #   # | filter {($in | str length) > 0}
  #   | parse "{key}={value}"
  #   | transpose -r -d
  #   | update value {str trim -c '"'}

  {}
}

def load-dotenv --env [file: string] {
  let envs = (load-dotenv-file $file)

  load-env $envs
}

def update-dotenv [--file: string, envs] {
  let finalObj = (load-dotenv-file $file) | merge $envs

  $finalObj | transpose name value | each { $"($in.name)=($in.value)" } | str join "\n" | save -f $file

  $finalObj
}

def ucfirst [s] {
  let first = ($s | str substring 0..0 | str uppercase)
  let rest = ($s | str substring 1..-1)
  $first + $rest
}

def whatever [command: closure] {
  try {
    let output = do $command

    return { success: true, output: $output }
  } catch { |err|
    return { success: false, err: $err }
  }
}

def finally [command: closure, finally: closure] {
  try {
    do $command
  } catch { |err| error make $err } finally { do $finally }
}

def retry [--wait: duration = 1sec, times: number, command: closure] {
  mut tries = 0

  loop {
    $tries = $tries + 1
    let currTries = $tries

    try {
      do $command
      return 0
    } catch { |err|
      if ($currTries >= $times) {
        error make $err
      } else {
        sleep $wait
      }
    }
  }
}

def watching [command: closure] {
  while true {
    let out = (do $command)
    clear
    print $"(date now)\n"
    print $out
    sleep 1sec
  }
}

def project_desired [] {
  let proj = (open /tmp/desired_project)

  project $proj
}

def dot [] {
  p Dotfiles
}


def curl_paste [label = ""] {
  mut curlCode = (pbpaste)

  $curlCode = $curlCode | str replace -r -a " \\\\\\n" "\n  "
   | str replace -r -a "^curl -i" "curl"
   | str replace -r -a "^curl" "  curl -i --no-progress-meter"

  $curlCode = $"\(\n($curlCode)\n\)"

  mkdir _billy/scratch

  let d = date now | format date "%Y-%m-%d_%H-%M"
  let path = $"_billy/scratch/curl_($d)_($label).nu"

  $curlCode | save -f $path

  $"nu ($path)" | pbcopy
}



def cln [] {
  tmux clear-history;
  clear;
  tmux clear-history;
}

def glog [branch?] {
  print ""
  colorp xterm_fuchsia "------------------"
  print ""
  git log --reverse -n 10 --format=format:'%C(bold blue)%h%C(reset) %C(bold green)(%ar)%C(reset) %C(bold magenta)— %ae%C(reset) %C(bold yellow)%d%C(reset) %n''%C(white)%s%C(reset) %n' ($branch | default "HEAD")
  print ""
  colorp xterm_fuchsia "------------------"
  print ""
}

def graphg [] {
  git log --graph --format=format:'%C(bold blue)%h%C(reset) - %C(bold cyan)%aD%C(reset) %C(bold green)(%ar)%C(reset)%C(bold yellow)%d%C(reset)%n''%C(white)%s%C(reset) %C(bold white)— %an%C(reset)' --abbrev-commit --all
}

def ps-tree [pid: number] {
  mut proceses = ps | where pid == $pid
  mut tab = $proceses


  loop {
    if ($proceses | length) < 1 {
      break
    }

    if ($proceses | get 0 | get ppid) < 2 {
      break
    }
    let ppid = $proceses | get 0 | get ppid
    $proceses = ps | where pid == $ppid

    print $ppid
    print $proceses

    $tab = $proceses | append $tab
  }


  $tab
}

def jobs [] {
  pueue status --json | from json | get tasks | values | insert stat { $in.status | columns | get 0 }
    | insert cmd { $in.command | split row " " | get 0 | path basename }
    | insert start {
      let start = $in.status | values | get 0 | get start?

      if $start == null { return "-" }
      $start | into datetime
    }
    | insert dur {
      let stop = $in.status | values | get 0 | get end?

      if $stop == null { return "-" }

      colored_raw xterm_darkslategray2 ((($stop | into datetime) - $in.start) | format duration min)
    }
    | select id label stat cmd start dur
    | reverse
}

def keyval [key, val?] {
  mkdir _billy/var/keyval
  let keyvalPath = $"_billy/var/keyval/($key).json"

  if ($val == null) {
    let wrapped = open_safe $keyvalPath

    $wrapped | get value?
  } else {
    ({ value: $val }) | to json | save -f $keyvalPath
  }
}

def open_safe [path] {
  if ($path | path exists) {
    opn ($path | path expand)
  }
}

def green [value] {
  echo $'(ansi xterm_yellow2)($value)(ansi reset)'
}

def colored [color, value] {
  print $'(ansi $color)($value)(ansi reset)'
}

def colored_raw [color, value] {
  $'(ansi $color)($value)(ansi reset)'
}

def random-hash [l = 5] {
  random chars -l 32 | str replace -a " " "" | str substring 0..$l | str lowercase
}

def pqueue_spawn [] {
  let pidfile = "~/Library/Application Support/pueue/pueue.pid";
  let pid = (open_safe $pidfile | into int)

  if ((ps | where pid == $pid | length) == 0) {
    pueued -d
  }
}


def ln_conf [_path, dest?: string] {
  let home = ("~" | path expand)

  let distPath = ($dest | default "~/.config"| path expand)
  let sourncPath = $"("~" | path expand)/p/dot/($_path)" | path expand

  whatever { ln -s $sourncPath $distPath }
}

def ln_conf_all [] {
  ln_conf kitty
  ln_conf nushell
  ln_conf nvim_pure
  ln_conf phoenix
  ln_conf dist
  ln_conf nvim
  ln_conf kitty
  ln_conf vim
  ln_conf bin
  ln_conf dist
  ln_conf karabiner
  ln_conf ghostty
  ln_conf loader.js
  ln_conf raycast/scripts
  ln_conf yazi
  ln_conf hammerspoon ~/.hammerspoon
  ln_conf .gitignore
  ln_conf tmux.conf
  ln_conf term.tmux.conf
  ln_conf tmux_session

  ln_conf .claude/settings.local.json
}

def reopen_pheanix [] {
  whatever { killall Phoenix }
  opn /Applications/Phoenix.app/
}

def print_current_env [] {
  let current_date = (date now | format date "%Y-%m-%d")
  let commit_info = (git log --pretty=format:"%h :: %s" -n 1)

  colored xterm_orchid $" ($commit_info)"
  colored xterm_greenyellow $" (date now | format date '%Y-%m-%d %H:%M:%S')"
  colored xterm_orchid $env.AWS_PROFILE
}

def notifying [--desc: string, msg, what: closure] {
  let res = whatever $what

  let des = $desc | default $"Returned with code: ($res)"

  let warnIcon =  ('{ "ok": "\u26a0\ufe0f" }' | from json | get ok)
  let okIcon =  ('{ "ok": "\u2705" }' | from json | get ok)

  let icon = if $"($res)" == "1" { $"($warnIcon) " } else { $"($okIcon) " }
  let sound = if $"($res)" == "1" { $"Funk" } else { $"xx" }

  terminal-notifier -sound $sound -message $des -title $"($icon)($msg)"

  store_notification $msg $res

  colored xterm_grey27 "-------------\n"
  print_current_env
}

def fh [--noSort] {
  let fl = (mktemp -p /tmp --suffix .nu)

  let noSortArg = if $noSort { ["--no-sort"] } else { [] }

  let cmd = (
    history | where cwd == (pwd) | reverse | uniq-by command | get command
      | where ($it | str length) < 200
      | where ($it | str length) > 9
      | each { $in | nu-highlight }
      | str join "\n"
      | fzf --ansi --extended ...$noSortArg
  )

  commandline edit $cmd
}

def push_as [src: string, dest: string] {
  docker tag $src $dest
  docker push $dest
}

def buildPath [path: string] {

  let dir = $path
  let name = $path | path basename
  let hash = $path | hash md5 | str substring 1..5
  let tag = $"($name)_($hash)"

  print { building: $path, ver: 13, name: $name, hash: $hash, tag: $tag, dir: $dir }

  docker build --progress plain -t $tag $dir
  print "---------"
  print ""
  print "---------"

  return $tag
}

def --wrapped buildRun [path: string, ...args] {
  docker run -it (buildPath $path) ...$args
}

def sv [path, --immutable(-i)] {
  let content = $in
  let dir = ($path | path dirname)

  if $dir != "" {
    ^mkdir -p $dir
  }

  if not $immutable or not ($path | path exists) or $content != (^cat -- $path) {
    $content | save --force $path
  }

  $content
}

def tofile [
  prefix: string = "tmp"
] {
  let tmp = (mktemp --tmpdir $"($prefix).XXXXXX")
  $in | save -f $tmp
  $tmp
}

def mvs [path, target] {
  let dir = ($target | path dirname)

  if $dir != "" {
    mkdir $dir
  }

  mv $path $target
}

def cps [path, target] {
  let dir = ($target | path dirname)

  if $dir != "" {
    mkdir $dir
  }

  cp -r $path $target
}

def inbox_box [name] {
  let name = $"($name)_(random-hash)"
  let path =  $"~/Downloads/($name)" | path expand

  mkdir $path
  rv $path

  $path
}

def e [file] {
  ~/.config/bin/nvr_editor $file
}

def watch_copy [file] {
  cat $file | pbcopy
  watch $file { cat $file | pbcopy }
}

def --wrapped rge [...args] {
  rg --ignore-file ('~/.config/global.ignore' | path expand) ...$args
}

def --env nore_set_env [name, value] {
  if $name not-in $env {
    let update = { $name: $value }

    load-env $update
  }
}

def --env y [...args] {
	yazi ...$args
}

def ring [size = 10] {
  let len = $in | length
  print $len

  let start = [($len - $size), 0] | math max

  print { start: $start }

  $in |  slice $start..$len
}


let npath = "~/.local/share/nvim/notifications.json"

def store_notification [msg, status] {
  let notification = {
    message: $msg,
    date: (date now | format date "%+"),
    pwd: (pwd),
    branch: (branch),
    status: $status,
  }

  mut notifications = open_safe $npath | default [] | append $notification | ring 10

  $notifications | to json | sv $npath
}

def list_notifications [] {
  mut notifications = open_safe $npath | default [] | update date { $in | into datetime }
    | update status { if $in == 0 { $"(ansi green)success" } else { $"(ansi red_bold)error" } }
    | update pwd { $in | path expand | path relative-to $"($env.HOME)/p" }
    | where date > ((date now) - 12hr)
    | select -o date status message pwd branch

  print $notifications
}

def copy [] {
  $in | pbcopy

  _nvim_sync_clipboard

  $in
}

def last_dw [] {
  ls ~/Downloads/ | sort-by modified | last | get name
}

def persist_clipboard [$prefix = "cp"] {
  let id = $"($prefix)_(random-hash)"

  pbpaste | sv $"/tmp/cp/($id)"

  $"\(cp_restore ($id))" | pbcopy

  cp_restore $id
}

def cp_restore [$id] {
  opn $"/tmp/cp/($id)"
}

def status_color [] {
  mut color = "red_bold"

  if $in == "online" { $color = "green_bold" }
  if $in == "running" { $color = "green_bold" }

  $"(ansi $color) ($in)"
}

def pm2_ls [] {
  let ns = (pwd | path basename)

  pm2 jlist | from json | where pm2_env.namespace == $ns | update name { $in | str replace $"-($ns)" "" }
    | select name pid pm2_env.status pm2_env.pm_uptime
    | rename name pid status uptime
    | update uptime { $"($in / 1000 | math round)" | into datetime -f '%s' }
    | update status { $in | status_color }
}

def silence [] {
  $in | lines | where ($it | str contains "[PM2]") | | each { print $in }

  print "\n"
}

def --wrapped pm2_command [cmd, ...services] {
  let ns = (pwd | path basename)

  mut ser = $services

  mut services_ns = $services | each { $"($in)-($ns)" }

  if (($services_ns | length) == 0) {
    $services_ns = [$ns]
  }

  pm2 $cmd ...$services_ns | silence

  pm2_ls
}

def --wrapped p [cmd, ...args] {
  pm2_command $cmd ...$args
}

def --wrapped pm2_stop [...services] {
  pm2_command stop ...$services
}

def --wrapped pm2_start [...services] {
  pm2_command start ...$services
}

def --wrapped pm2_restart [...services] {
  pm2_command restart ...$services
}

def defnull [defval] {
  if $in == "" {
    return $defval
  }

  if $in == null {
    return $defval
  }

  $in
}

def dt [fmt?: string] { date now | format date ($fmt | default "%D" ) }

def --wrapped build [--args: any, ...rest] {
  mut eargs = []

  for $x in ($args | transpose | rename k v) {

    $eargs = $eargs | append "--build-arg" | append $"($x.k)=($x.v)"
    print $x
  }

  docker build --progress plain ...$eargs ...$rest
}

def --wrapped gpt [...args] {
  let url = {
    scheme: https, host: "chatgpt.com", params: {
      temporary-chat: "true",
      mode: "gpt-5",
      hints: "search",
      q: ($args | str join " "),
    }
  } | url join
  opn $url
}

def pdot [] {
  p Dotfiles
}


def tmp [suffix = ""] {
  in /tmp { mktemp -t --suffix $suffix}
}

def get_cached [url] {
  once $url { random-hash }
}

def jsonl [] {
  $in | lines | each { $in | from json }
}

def raw [] {
  $in | str join "\n"
}

def tmpd [suffix = ""] {
  in /tmp { mktemp -d -t --suffix $suffix}
}

def code_hash [] {
  $"(git diff | md5)_(git rev-parse HEAD)" | md5 | str substring 0..10
}

def files [path = "."] {
  rg --hidden --files $path | fzf --min-height=20 --margin=10,2 --layout=reverse --preview 'bat --style=numbers --color=always --line-range :500 {}' | lines | each { edit $in }
}

def filesw [path = "."] {
  while true { files $path; sleep 200ms }
}

def app [name] {
  open -a $name
}

# cheatsheet:
# basic: if-else, for over array, array filter
# regexp: match, replace

def apps [] {
  let apps = (ls /Applications /System/Applications | gt name)

  whatever {
    let app = $apps | each { $in | path basename | str replace -r '\..+' '' } | str join "\n"
      | fzf --min-height=20 --margin=10,20 --layout=reverse

    app $app
  }

  exit
}

def bang [...args] {
  let q = $args | str join " "

  let url = {
    scheme: https
    host: "duckduckgo.com"
    params: {
      q: $"($q) !"
    }
  } | url join

  opn $url
}


def cal [] {
  app Calendar
}

def tmp_mail [] {
  "lasek.accounts@icloud.com" | copy
}

def once [id: string, cl: closure] {
  let file = $"/tmp/($id | md5)";

  if ($file | path exists) {
    opn --raw $file | from json | gt value
  } else {
    let output = (do $cl)

    { value: $output } | to json | save $file

    $output
  }
}

def free_port [] {
  let last = (opn /Users/billy/p/_billy/free_port | into int)

  $last + 1 | sv /Users/billy/p/_billy/free_port
}

def execute_curl [curlBody] {
  bash -c ($curlBody | str replace "curl" "curl -is" | tee { $in | bat -l bash })
}

def danger [$msg = "the action is dangerous, do you want to continue? (y/n)"] {
  print $msg
  let response = input
  if $response != "y" {
    exit 1
  }
}

def cleanup [] {
  git add .;
  git reset --hard HEAD;
  git clean -fd
}

def ilike [col, reg] {
  $in | where ($it | get $col) =~ $"\(?i)($reg)"
}

# Claude Code entrypoint
def --wrapped cl [--print(-p), --auto(-a), --sonnet(-s), ...args] {
  mut clArgs = []

  $env.CLAUDE_CODE_HIDE_ACCOUNT_INFO = "1"
  $env.IS_DEMO = "1"

  if $print {
    $clArgs = ($clArgs | append "-p")
  }

  if $auto {
    $clArgs = ($clArgs | append "--enable-auto-mode")
  }

  # Append the prompt itself
  $clArgs = ($clArgs | append ($args | str join " "))

  let model = if $sonnet { "claude-sonnet-4-6" } else { "claude-opus-4-6" }

  # print $clArgs
  $in | claude ...$clArgs
}

def pbar [
  current: int,
  total: int = 100,
  --width: int = 30  # bar width in characters
] {
  let pct = ($current / $total * 100 | math round)
  let filled = ($current / $total * $width | math round | into int)
  let empty = $width - $filled
  let bar = $"('' | fill -c '█' -w $filled)('' | fill -c '░' -w $empty)"

  $"[($bar)] ($pct)%"
}

def "git tree" [] {
  git log --oneline --graph --decorate --all
}

def "diff main" [] {
  git diff $"($env.MAIN_BRANCH)...HEAD"
}

def "s main" [] {
  git diff --stat $"($env.MAIN_BRANCH)...HEAD"
}

def diff [ref?: string] {
  if $ref != null {
    git diff $"($ref)^" $ref
    return
  }

  git diff HEAD
}

def nenv [name, value] {
  let b64value = $value | base64

  nvr -c $"lua _G.__term_envs.($name) = vim.base64.decode\('($b64value)')";
}

def s [] {
  git add .
  git diff --stat HEAD
}

def "from epoch" [] { $in | into datetime -f '%s' }
def "from entries" [] { $in | transpose -d -r }
def "from jsonl" [] { $in | lines | each { $in | from json }}

def --wrapped "ssh exec" [host, ...args] {
  let $argsStr = (bash -c 'printf "%q " "$@"' 0 ...$args)

  mut args = []

  ssh -qt $host $argsStr
}

def imgpaste [path = "images"] {
  let $path = default ($"($path)/(date now | format date "%Y-%m-%d")-(random pass -s).png")

  osascript -e 'set pngData to the clipboard as «class PNGf»' -e 'set f to open for access POSIX file "/tmp/clipboard.png" with write permission' -e 'write pngData to f' -e 'close access f'
  mv /tmp/clipboard.png ($path | path expand)
  $path | copy
}

def edit_clip [] {
  let path = (mktemp --suffix ".json" --dry)

  pbpaste | sv $path

  nvim $path

  cat $path | pbcopy
}

def parse_all [parsers] {
  let input = $in

  for p in $parsers {
    let result = $input | parse $p

    if ($result | length) != 0 {
      return $result | first
    }
  }
}

def link [--force(-f), source: path, path: path] {
  let target_type = ($path | path type | default null)

  if ($target_type | is-not-empty) {
    if $force and $target_type == "symlink" {
      rm $path
    } else {
      error make { msg: $"path already exists: ($path)" }
    }
  }

  let parent = $path | path parse | get parent

  if ($parent | is-not-empty) {
    mkdir $parent
  }

  ln -s ($source | path expand) ($path | path expand)
}

def dua [dir: path] {
  du -a ($dir | path join '*' | into glob) | reject apparent | sort-by -r physical
}

def summary [] {
  let data = $in
  $in | columns | each { |col|
    {
      col: $col
      val: (whatever { $data | get $col | math sum })
    }
  }
  | each {
    if ($in.val.success) {
       { col: $in.col, val: $in.val.output }
    } else {
      { col: $in.col, val: "-----" }
    }
  }
  | from entries
  | let patch

  $data | append $patch
}

def align [char = ":", --mode = "left"] {
  $in | lines | each { $in | split row $char | each { $in | str trim } } | let parts

  # let cols = ($parts | get 0 | length) - 1
  let cols = (($parts | each { $in | length }) | math max) - 1

  let sizes = 0..$cols | each { |idx| ($parts | each { $in | gt $idx | default "" | str length } | math max) }

  $parts | each { |line|
    let lastcol = ($line | length) - 1
    0..$cols | each { |idx|
      let last = $idx == ($lastcol)

      if $idx > $lastcol { return "" }

      let localchar = (
        if ((not $last) and $mode == "left") { $char } else { "" }
      )

      let txt = $"($line | gt $idx)($localchar)"
      let size = ($sizes | gt $idx) + ($localchar | str length)

      let filled = $txt | fill -w $size -c " "

      if ($mode == "right" and not $last) {
        $"($filled) ($char)"
      } else {
        $filled
      }


    } | str join " "
  } | str join "\n"
}


def clip [-p] {
  if $p {
    persist_clipboard
    _nvim_sync_clipboard
    return (pbpaste)
  }

  let input = $in
  if ($in != null) {
    $input | pbcopy
    _nvim_sync_clipboard
  } else {
    pbpaste
  }
}


def "ghost focus" [name] {
  (
    osascript -e $'
    tell application "Ghostty"
        repeat with w in windows
            if name of w contains "($name)" then
                activate window w
                exit repeat
            end if
        end repeat
    end tell'
  )
}

def "ghost list" [] {
  (
    osascript -e '
    tell application "Ghostty"
        repeat with w in windows
            log ("" & (name of w))
        end repeat
    end tell'
  )
  | complete | get stderr | lines
}

def "ghost open" [$name] {
  ghost focus $name
  let list = (ghost list)

  if ($name not-in $list) {
    (
      osascript -e $'
      tell application "Ghostty"
        new window
        set term to focused terminal of selected tab of front window
        input text "cd ~/p/($name); nvim\n" to term
      end tell'
    )
  }
}

def gg [] {
  while true {
    let window = (p-path-compl | get value | to text | fzf | str trim)

    close-window
    sleep 10ms

    ghost open $window
  }
}

