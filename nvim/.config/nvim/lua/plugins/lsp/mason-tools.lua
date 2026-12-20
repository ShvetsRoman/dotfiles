-- MASON TOOLS
-- Автоматичне встановлення інструментів розробки.
-- Список інструментів береться з lua/core/formatting.lua, щоб не дублювати
-- його між Mason і conform.nvim.

local formatting = require("core.formatting")

return {
	{
		"WhoIsSethDaniel/mason-tool-installer.nvim",

		dependencies = {
			"mason-org/mason.nvim",
		},

		opts = {
			-- ІНСТРУМЕНТИ ДЛЯ ВСТАНОВЛЕННЯ (єдине джерело — core.formatting.tools)
			ensure_installed = formatting.tools,

			-- Не оновлювати автоматично
			auto_update = false,

			-- Перевіряти та встановлювати під час запуску
			run_on_start = true,

			-- Затримка перед перевіркою
			start_delay = 3000,
		},
	},
}
