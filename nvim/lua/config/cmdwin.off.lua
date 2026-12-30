local M = {}

function M.open_float20()
 local buf = vim.api.nvim_create_buf(false, true) -- [scratch][nomodifiable]

 local opts = {
   relative = "editor",   -- relative to the full editor, not the cursor
   anchor = "SW",         -- South-West corner (bottom-left)
   row = vim.o.lines - 2, -- position from top (a bit above bottom)
   col = 6,               -- left edge
   width = 100,
   height = 20,
   style = "minimal",
   border = { "","","", "▐","","","","▌" },
   noautocmd = true,
 }

 local win = vim.api.nvim_open_win(buf, true, opts)

 vim.api.nvim_set_option_value("cursorline", true, { win = win })

 return buf
end


function wincmd()
 local buf = M.open_float20()

 vim.bo[buf].filetype = "vim"

 local history = {""}

 for i = 1, 100 do
   local cmd = vim.fn.histget(":", -i)
   if cmd == "" then break end
   history[#history + 1] = cmd
 end

 vim.api.nvim_buf_set_lines(buf, 0, -1, false, history)

 local function cr()
   local line = vim.api.nvim_get_current_line()

   vim.api.nvim_win_close(0, true)

   vim.fn.histadd(":", line)
   vim.cmd(line)
 end

 vim.keymap.set('n', '<cr>', cr, { buffer = buf })

end

vim.keymap.set('n', ':', wincmd)
