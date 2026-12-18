-- ФОРМАТУВАННЯ
-- conform.nvim: логіка та список форматувальників у lua/core/formatting.lua.

local formatting = require("core.formatting")

return {
	{
		"stevearc/conform.nvim",

		event = {
			"BufWritePre",
		},

		cmd = {
			"ConformInfo",
		},

		keys = {
			{
				"<leader>lf",

				function()
					require("conform").format({
						async = true,
						lsp_format = "fallback",
					})
				end,

				mode = {
					"n",
					"v",
				},

				desc = "Форматувати код",
			},
		},

		opts = formatting.opts(),

		init = function()
			-- Використовувати Conform для форматування через gq та оператор.
			vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"

			-- Команди доступні одразу після запуску Neovim.
			formatting.setup_commands()
		end,

		config = function(_, opts)
			require("conform").setup(opts)
		end,
	},
}
