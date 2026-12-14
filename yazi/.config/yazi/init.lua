-- Кольори панелей беремо з активної flavor-теми.
-- Чому не th.* напряму: init.lua виконується до того, як Yazi визначить
-- dark/light і застосує flavor, тож захоплені th.*:fg() кольори — це preset
-- (ANSI-імена на кшталт "cyan"), а не hex активної теми. Тому читаємо
-- flavor.toml напряму; th лишається лише як запасний варіант.
local config_dir = os.getenv("YAZI_CONFIG_HOME")
	or ((os.getenv("XDG_CONFIG_HOME") or ((os.getenv("HOME") or "") .. "/.config")) .. "/yazi")

local function read_file(path)
	local f = io.open(path, "r")
	if not f then
		return ""
	end
	local content = f:read("*a")
	f:close()
	return content or ""
end

local function flavor_name_from_theme(theme_toml)
	local dark = theme_toml:match('dark%s*=%s*"([^"]+)"')
	local light = theme_toml:match('light%s*=%s*"([^"]+)"')
	local is_light = rt.term.light()
	if is_light == nil then
		local bg = os.getenv("COLORFGBG")
		if bg then
			bg = tonumber(bg:match("(%d+)%s*$"))
			is_light = bg == 7 or (bg ~= nil and bg >= 9)
		end
	end
	if is_light and light then
		return light
	end
	return dark or light
end

local function parse_style_colors(content, colors)
	local section = ""
	for line in content:gmatch("[^\n]+") do
		local sec = line:match("^%s*%[(.-)%]")
		if sec then
			section = sec
		end
		local key = line:match("^%s*([%w_]+)%s*=%s*{.-}")
		if key and section ~= "" then
			local fg = line:match('fg%s*=%s*"([^"]+)"')
			local bg = line:match('bg%s*=%s*"([^"]+)"')
			if fg then
				colors[section .. "." .. key .. ".fg"] = fg
			end
			if bg then
				colors[section .. "." .. key .. ".bg"] = bg
			end
		end
	end
	return colors
end

local theme_toml = read_file(config_dir .. "/theme.toml")
local flavor_name = flavor_name_from_theme(theme_toml)
local theme_colors =
	parse_style_colors(read_file(config_dir .. "/flavors/" .. (flavor_name or "") .. ".yazi/flavor.toml"), {})
-- Стилі з theme.toml мають пріоритет над flavor (як у самому Yazi)
parse_style_colors(theme_toml, theme_colors)

local function theme_fg(id, fallback)
	return theme_colors[id] or fallback
end

require("full-border"):setup({
	-- Available values: ui.Border.PLAIN,ui.Border.ROUNDED
	-- type = ui.Border.ROUNDED,
})

-------------------------------------------------------------------------------
-- 1. HEADER LINE: githead.yazi (Верхня панель; кольори — з активної теми)
-------------------------------------------------------------------------------
require("githead"):setup({
	branch_color = theme_fg("mgr.cwd.fg", th.mgr.cwd:fg()),
	remote_branch_color = theme_fg("mgr.find_position.fg", th.mgr.find_position:fg()),
	tag_color = theme_fg("mgr.find_position.fg", th.mgr.find_position:fg()),
	commit_color = theme_fg("mgr.find_position.fg", th.mgr.find_position:fg()),
	behind_remote_color = theme_fg("notify.title_error.fg", th.notify.title_error:fg()),
	ahead_remote_color = theme_fg("notify.title_info.fg", th.notify.title_info:fg()),
	stashes_color = theme_fg("mgr.find_position.fg", th.mgr.find_position:fg()),
	state_color = theme_fg("notify.title_warn.fg", th.notify.title_warn:fg()),
	staged_color = theme_fg("notify.title_info.fg", th.notify.title_info:fg()),
	unstaged_color = theme_fg("notify.title_warn.fg", th.notify.title_warn:fg()),
	untracked_color = theme_fg("mgr.cwd.fg", th.mgr.cwd:fg()),

	-- Гліфи розділювачів (мають збігатися з нижньою панеллю)
	-- separator_open       = "",
	-- separator_close      = "",
	-- separator_open_thin  = "",
	-- separator_close_thin = "",

	-- Спеціальні кастомні іконки статусів Git (Nord-палітра)
	-- Якщо статус спокійний - Nord14 (Зелений),якщо є зміни - Nord13 (Жовтий)
	git_symbols = {
		clean = "✔",
		staged = "●",
		modified = "✚",
		untracked = "…",
		ignored = "☒",
		conflict = "✖",
	},
})

-------------------------------------------------------------------------------
-- 2. STATUS LINE: yaziline.yazi (Нижня панель; кольори — з активної теми)
-------------------------------------------------------------------------------
require("yaziline"):setup({
	-- color і secondary_color навмисно не задаємо: плагін сам бере їх із th
	-- під час рендеру — режим динамічно (th.mode.normal/select/unset)
	default_files_color = theme_fg("tabs.inactive.fg", th.tabs.inactive:fg()),
	selected_files_color = theme_fg("mgr.count_selected.bg", th.mgr.count_selected:bg()),
	yanked_files_color = theme_fg("mgr.count_copied.bg", th.mgr.count_copied:bg()),
	cut_files_color = theme_fg("mgr.count_cut.bg", th.mgr.count_cut:bg()),

	-- Символ виділення
	select_symbol = "",

	-- Стиль розділювачів
	separator_style = "liney",
	-- separator_style = "angly",

	-- Powerline гліфи для побудови статус-бару
	-- separator_open       = "",
	-- separator_close      = "",
	-- separator_open_thin  = "",
	-- separator_close_thin = "",
	-- separator_head       = "",
	-- separator_tail       = "",

	show_background = true,
	filename_truncate_len = 25,
})
-------------------------------------------------------------------------------
-- 2.1. YAZILINE EXTENSION: OWNER / GROUP
-------------------------------------------------------------------------------
Status:children_add(function()
	local h = cx.active.current.hovered

	if not h or ya.target_family() ~= "unix" then
		return ""
	end

	return ui.Line({
		ui.Span(ya.user_name(h.cha.uid) or tostring(h.cha.uid)):fg("magenta"),
		ui.Span(":"),
		ui.Span(ya.group_name(h.cha.gid) or tostring(h.cha.gid)):fg("magenta"),
		ui.Span(" "),
	})
end, 500, Status.RIGHT)
