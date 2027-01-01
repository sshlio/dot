local patterns = {
  "%(%s*$",  -- line ends with '('
  "%{%s*$",  -- line ends with '{'
  "%[%s*$",  -- line ends with '['
  "%:%s*$",  -- line ends with '['

  " then$", "^then$",   -- ends with 'then'
  " else$", "^else$",   -- ends with 'else'
  " do$",   "^do$",   -- ends with 'else'

  "^%s*function",
  "%sfunction%(%)$",
  "%(function%(%)$",
  "%,function%(%)$",
  "%s*%<[^/][^%>]*[^/]%>$",   -- html tags, not</div>
}

vim.keymap.set('n', 'p', function()
  local lines = vim.fn.getreg("0", 1, true)

  if #lines == 0 then return end

  vim.fn.setreg("v", lines, "V")

  local currline = vim.fn.line('.')
  local nonblank = vim.fn.prevnonblank(currline)
  local linecontent = nonblank > 0 and vim.fn.getline(nonblank) or ""
  local extra = false

  for _, pat in ipairs(patterns) do
    if linecontent:match(pat) then
      extra = true
      break
    end
  end

  local replace_blank = currline ~= nonblank
  if replace_blank then
    vim.fn.setline('.', linecontent)
  end

  vim.cmd.normal({ '"v]p', bang = true })

  if extra then
    vim.cmd.normal({ #lines .. '>>', bang = true })
  end

  if replace_blank then
    vim.api.nvim_buf_set_lines(0, currline - 1, currline, false, {})
  end

  local first = replace_blank and currline or currline + 1
  local last = first + #lines - 1

  vim.api.nvim_win_set_cursor(0, { first, 0 })
  vim.cmd.normal({ '^', bang = true })

  vim.fn.setpos("'[", { 0, first, 1, 0 })
  vim.fn.setpos("']", { 0, last, math.max(1, #vim.fn.getline(last)), 0 })
end)


