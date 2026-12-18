-- ФОРМАТУВАННЯ
-- Спільні налаштування форматування коду для conform.nvim.
-- Сам плагін підключається у lua/plugins/lsp/formatting.lua.

local M = {}

-- Зовнішні форматувальники, які використовує конфігурація.
M.tools = {
	"stylua",
	"shfmt",
	"prettier",
	"php-cs-fixer",
}

-- Відповідність типів файлів і форматувальників.
M.formatters_by_ft = {
	-- Lua
	lua = { "stylua" },

	-- Shell
	sh = { "shfmt" },
	bash = { "shfmt" },
	zsh = { "shfmt" },

	-- JSON
	json = { "prettier" },
	jsonc = { "prettier" },

	-- YAML
	yaml = { "prettier" },

	-- Markdown
	markdown = { "prettier" },

	-- HTML
	html = { "prettier" },

	-- CSS
	css = { "prettier" },
	scss = { "prettier" },

	-- JavaScript
	javascript = { "prettier" },
	javascriptreact = { "prettier" },

	-- TypeScript
	typescript = { "prettier" },
	typescriptreact = { "prettier" },

	-- PHP
	php = { "php_cs_fixer" },
}

-- Додаткові параметри окремих форматувальників.
M.formatters = {
	shfmt = {
		append_args = {
			"-i",
			"4",
			"-ci",
		},
	},
}

-- Форматування під час збереження файлу.
function M.format_on_save(bufnr)
	-- Не форматувати спеціальні буфери.
	if vim.bo[bufnr].buftype ~= "" then
		return
	end

	-- Можна вимкнути глобально:
	-- :lua vim.g.disable_autoformat = true
	-- або тільки для поточного буфера:
	-- :lua vim.b.disable_autoformat = true
	if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
		return
	end

	return {
		timeout_ms = 1000,

		-- Якщо зовнішнього форматувальника немає,
		-- використовувати форматування LSP.
		lsp_format = "fallback",
	}
end

-- Повертає опції для conform.nvim.setup().
function M.opts()
	return {
		formatters_by_ft = M.formatters_by_ft,
		formatters = M.formatters,
		format_on_save = M.format_on_save,

		-- ПАРАМЕТРИ ФОРМАТУВАННЯ
		default_format_opts = {
			lsp_format = "fallback",
		},

		notify_on_error = true,
		notify_no_formatters = false,
	}
end

-- Перевірка доступності зовнішніх форматувальників.
function M.check_tools()
	local lines = {}
	for _, tool in ipairs(M.tools) do
		lines[#lines + 1] = string.format(
			"%-14s %s",
			tool,
			vim.fn.executable(tool) == 1 and "доступний" or "не знайдений"
		)
	end
	vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO, { title = "Форматери" })
end

-- Реєстрація команд форматування. Викликається під час старту,
-- тому команди доступні до першого форматування чи збереження файлу.
function M.setup_commands()
	if vim.fn.exists(":FormatDisable") ~= 0 then
		return
	end

	vim.api.nvim_create_user_command("FormatDisable", function(args)
		if args.bang then
			vim.b.disable_autoformat = true
			vim.notify("Автоформатування вимкнено для поточного буфера")
		else
			vim.g.disable_autoformat = true
			vim.notify("Автоформатування вимкнено глобально")
		end
	end, {
		desc = "Вимкнути форматування під час збереження",
		bang = true,
	})

	vim.api.nvim_create_user_command("FormatEnable", function()
		vim.g.disable_autoformat = false
		vim.b.disable_autoformat = false
		vim.notify("Автоформатування увімкнено")
	end, {
		desc = "Увімкнути форматування під час збереження",
	})

	vim.api.nvim_create_user_command("FormatTools", function()
		M.check_tools()
	end, {
		desc = "Перевірити доступність зовнішніх форматувальників",
	})
end

return M
