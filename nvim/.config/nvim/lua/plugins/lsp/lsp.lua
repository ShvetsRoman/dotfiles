-- LSP
-- Mason-lspconfig + nvim-lspconfig.
-- Спільні налаштування та список серверів лежать у lua/core/lsp.lua,
-- а параметри окремих серверів — у каталозі lsp/.

return {
	{
		"mason-org/mason-lspconfig.nvim",

		lazy = false,

		dependencies = {
			{
				"mason-org/mason.nvim",
				opts = {
					ui = {
						border = "rounded",
						icons = {
							package_installed = "✓",
							package_pending = "➜",
							package_uninstalled = "✗",
						},
					},
				},
			},
			{
				"neovim/nvim-lspconfig",
				lazy = false,
			},
		},

		config = function()
			require("core.lsp").setup()
		end,
	},
}
