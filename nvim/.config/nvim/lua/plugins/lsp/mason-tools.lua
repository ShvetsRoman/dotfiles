-- MASON TOOLS
-- Автоматичне встановлення інструментів розробки

return {
	{
		"WhoIsSethDaniel/mason-tool-installer.nvim",

		dependencies = {
			"mason-org/mason.nvim",
		},

		opts = {
			-- ІНСТРУМЕНТИ ДЛЯ ВСТАНОВЛЕННЯ
			ensure_installed = {
				-- Lua
				"stylua",

				-- Shell
				"shfmt",

				-- Web / JSON / YAML / Markdown
				"prettier",

				-- PHP
				"php-cs-fixer",
			},

			-- Не оновлювати автоматично
			auto_update = false,

			-- Перевіряти та встановлювати під час запуску
			run_on_start = true,

			-- Затримка перед перевіркою
			start_delay = 3000,
		},
	},
}
