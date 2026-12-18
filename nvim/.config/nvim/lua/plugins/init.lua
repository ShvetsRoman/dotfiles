-- Точка імпорту специфікацій плагінів.
-- lazy.nvim не завантажує файли з підкаталогів автоматично,
-- тому кожен тематичний каталог імпортується явно.
return {
	{ import = "plugins.coding" },
	{ import = "plugins.lsp" },
	{ import = "plugins.ui" },
}
