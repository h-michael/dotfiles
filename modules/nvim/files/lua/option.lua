local opt = vim.opt
local api = vim.api

opt.ignorecase = true
-- If the search pattern contains upper case characters, override ignorecase
-- option.
opt.smartcase = true

-- Enable incremental search.
opt.incsearch = true
-- Don't highlight search result.
opt.hlsearch = false

-- Searches wrap around the end of the file.
opt.wrapscan = true

-- Smart insert tab setting.
opt.smarttab = true
-- Exchange tab to spaces.
opt.expandtab = true
-- Substitute <Tab> with blanks.
opt.tabstop = 2
-- Spaces instead <Tab>.
opt.softtabstop = 2
-- Autoindent width.
opt.shiftwidth = 2
-- Round indent by shiftwidth.
opt.shiftround = true

-- Enable smart indent.
opt.autoindent = true
opt.smartindent = true

-- Enable modeline.
opt.modeline = false
opt.modelineexpr = false

-- Use clipboard register.
opt.clipboard:append({ "unnamedplus" })

-- Over SSH or headless panes (where Wayland/X11 clipboard tools are unavailable),
-- send yanks via OSC 52 so the client terminal clipboard receives them.
-- Mirror yanks to a shared state file for paste because herdr does not forward
-- OSC 52 reads; this allows plain `p` across Neovim instances on the same host.
if vim.env.SSH_CONNECTION or vim.env.SSH_TTY or (not vim.env.WAYLAND_DISPLAY and not vim.env.DISPLAY) then
	local osc52 = require("vim.ui.clipboard.osc52")
	local copy_plus = osc52.copy("+")
	local copy_star = osc52.copy("*")
	local state_dir = vim.fn.stdpath("state")
	local clip_path = state_dir .. "/clipboard.json"

	local function write_shared_clipboard(lines, regtype)
		if not vim.uv.fs_stat(state_dir) then
			vim.fn.mkdir(state_dir, "p")
		end
		local payload = vim.json.encode({ lines = lines, regtype = regtype })
		local tmp_path = clip_path .. "." .. vim.fn.getpid() .. ".tmp"
		local ok = pcall(vim.fn.writefile, { payload }, tmp_path)
		if ok then
			vim.uv.fs_rename(tmp_path, clip_path)
		end
	end

	local function read_shared_clipboard()
		if not vim.uv.fs_stat(clip_path) then
			return { {}, "v" }
		end
		local ok_read, content = pcall(vim.fn.readfile, clip_path)
		if not ok_read or #content == 0 then
			return { {}, "v" }
		end
		local ok_dec, data = pcall(vim.json.decode, table.concat(content, "\n"))
		if not ok_dec or type(data) ~= "table" or type(data.lines) ~= "table" then
			return { {}, "v" }
		end
		return { data.lines, data.regtype or "v" }
	end

	local function copy_and_mirror(sender)
		return function(lines, regtype)
			write_shared_clipboard(lines, regtype)
			sender(lines, regtype)
		end
	end

	vim.g.clipboard = {
		name = "OSC 52 + shared state file",
		copy = {
			["+"] = copy_and_mirror(copy_plus),
			["*"] = copy_and_mirror(copy_star),
		},
		paste = {
			["+"] = read_shared_clipboard,
			["*"] = read_shared_clipboard,
		},
	}
end

-- Enable backspace delete indent and newline.
opt.backspace = { "indent", "eol", "start" }

-- Highlight <>.
opt.matchpairs:append("<:>")

-- Display another buffer when current buffer isn't saved.
opt.hidden = true

-- Don't redraw while executing macros (good performance config)
opt.lazyredraw = true

-- Search home directory path on cd.
-- But can't complete.
--  set cdpath+=~

-- Enable folding.
-- opt.foldenable = true
-- opt.foldmethod = 'expr'
-- opt.foldmethod = 'marker'
-- Show folding level.
opt.foldcolumn = "1"
--opt.fillchars = { vert: '|' }
-- Use vimgrep.
-- set grepprg=internal
-- Use grep.
opt.grepprg = "grep -inH"

-- Exclude = from isfilename.
opt.isfname:remove("=")

-- Keymapping timeout.
--opt.timeout timeoutlen=3000 = ttimeoutlen=100

-- CursorHold time.
-- set updatetime=1000

-- Don't create backup.
opt.writebackup = false
opt.backup = false
opt.backupdir:remove(".")

opt.swapfile = true
opt.directory:remove(".")

-- Set undofile.
opt.undofile = true
local undo_dir = vim.fn.stdpath("data") .. "/undo"
if not vim.uv.fs_stat(undo_dir) then
	vim.fn.mkdir(undo_dir, "p")
end
opt.undodir = undo_dir

-- Enable virtualedit in visual block mode.
opt.virtualedit = "block"

-- opt.keyword = help.
opt.keywordprg = ":help"

-- Disable paste.
--autocmd MyAutoCmd InsertLeave *
--      \ if &paste | setlocal nopaste | echo 'nopaste' | endif |
--      \ if &l:diff | diffupdate | endif

-- Update diff.
--autocmd MyAutoCmd InsertLeave * if &l:diff | diffupdate | endif
opt.diffopt = "internal,algorithm:patience,indent-heuristic"

-- Use autofmt.
--opt.formatexpr = autofmt#japanese#formatexpr()

opt.helplang = { "en", "ja" }

-- Default home directory.
vim.t.cwd = vim.fn.getcwd()

-- Spell check
opt.spelllang = { "en", "cjk" }

--opt.nofixeol = true

-----------------------------------------------------------------------------
-- View:
--

opt.list = true
opt.listchars = {
	tab = "▸ ",
	trail = "-",
	extends = "»",
	precedes = "«",
	nbsp = "%",
}
-- Always display statusline but only last one.
opt.laststatus = 3
-- Height of command line.
opt.cmdheight = 1
-- Not show command on statusline.
-- set noshowcmd
-- Show title.
opt.title = false

opt.showtabline = 2

-- Turn down a long line appointed in 'breakat'
opt.linebreak = true
opt.showbreak = "\\"
opt.breakat = "\\	;:,!?"

-- Wrap conditions.
opt.whichwrap = "h,l,<,>,[,],~"
opt.breakindent = true
opt.wrap = true

opt.shortmess = "cFIoOWT"

-- Disable bell.
--opt.t_vb = false
opt.visualbell = false
opt.belloff = "all"

opt.wildmenu = true
opt.wildmode = "full"

opt.wildoptions = "pum"
-- Can supplement a tag in a command-line.
opt.wildoptions:append("tagfile")

-- Ignore compiled files
opt.wildignore = { "*.o", "*~", "*.pyc", "*/.git/*", "*/.hg/*", "*/.svn/*", "*/.DS_Store" }

-- Increase history amount.
opt.history = 10000
-- Display all the information of the tag by the supplement of the Insert mode.
opt.showfulltag = true

-- Completion setting.
opt.completeopt = "menuone"
opt.completeopt:append("noinsert")

-- Don't complete from other buffer.
opt.complete = "."

-- opt.popup menu max = height.
opt.pumheight = 20

opt.pumblend = 20

-- Report changes.
opt.report = 0

-- Maintain a current line at the time of movement as much as possible.
opt.startofline = false

-- Splitting a window will put the new window below the current one.
opt.splitbelow = true

-- Splitting a window will put the new window right the current one.
opt.splitright = true

-- opt.minimal width for current = window.
opt.winwidth = 30

-- opt.minimal height for current = window.
-- set winheight=20
opt.winheight = 1

-- opt.maximam maximam command line = window.
opt.cmdwinheight = 5

-- No equal window size.
opt.equalalways = false

-- Adjust window size of preview and help.
opt.previewheight = 10

opt.helpheight = 12

-- When a line is long, do not omit it in @.
opt.display = "lastline"

-- Display an invisible letter with hex format.
--set display+=uhex

-- For conceal.
opt.conceallevel = 2
opt.concealcursor = "niv"

--opt.colorcolumn = '79'

api.nvim_set_var("netrw_browse_split", 4)

opt.termguicolors = true
--let &t_8f = "\<Esc>[38;2;%lu;%lu;%lum"
--let &t_8b = "\<Esc>[48;2;%lu;%lu;%lum"

opt.showmode = false
opt.tags:append({ ".git/tags;", "codex.tags;" })

opt.inccommand = "split"

opt.signcolumn = "auto"

vim.o.winborder = "rounded"

opt.sessionoptions = "blank,buffers,curdir,folds,help,tabpages,winsize,winpos,terminal,localoptions"

vim.diagnostic.config({
	virtual_text = {
		-- virt_text_pos = 'eol'
		virt_text_pos = "eol_right_align",
		-- virt_text_pos = 'overlay'
		-- virt_text_pos = 'right_align'
		-- virt_text_pos = 'inline'
	},
})
