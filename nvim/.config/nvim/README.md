# Конфігурація Neovim

Персональна конфігурація Neovim 0.13 на базі `lazy.nvim`.
Коментарі та документація — українською.

## Структура

```
init.lua                  точка входу, порядок завантаження модулів
lazy-lock.json            зафіксовані версії плагінів
.stylua.toml              параметри форматування Lua (tabs, 120 колонок)

lua/
  config/                 модулі, що запускаються під час старту
    options.lua           базові опції Neovim
    keymaps.lua           глобальні клавіші
    autocmds.lua          глобальні автокоманди
    langmap.lua           українська розкладка для Normal/Visual
    lazy.lua              налаштування lazy.nvim
    palette.lua           палітра теми (генерується themes_manager)
    highlights.lua        підсвічування плаваючих вікон і плагінів
    transparency.lua      керування прозорістю (:Transparency)
    folding.lua           власні межі згортання для окремих filetype
  core/                   спільні модулі для конфігурацій плагінів
    filetypes.lua         додаткові розпізнавання типів файлів
    formatting.lua        форматувальники conform.nvim
    lsp.lua               список LSP-серверів, діагностика, LspAttach-мапи
  plugins/                специфікації lazy.nvim
    init.lua              явний імпорт тематичних каталогів
    coding/               treesitter, colorizer
    lsp/                  mason, mason-lspconfig, mason-tools, conform, blink.cmp
    ui/                   bufferline, lualine, which-key, noice, snacks, yazi

lsp/                      конфігурації окремих LSP-серверів (vim.lsp.config)
after/ftplugin/           локальні параметри для markdown, yaml
colors/                   згенеровані теми themes_manager
snippets/                 власні сніпети (завантажує blink.cmp)
```

## Плагіни та стек

Стек орієнтований на Lua, Shell, YAML/JSON і Docker:

- LSP: `lua_ls`, `bashls`, `jsonls`, `yamlls`, `dockerls`,
  `docker_compose_language_service`.
- Форматувальники: `stylua`, `shfmt`, `prettier`.
- UI: `bufferline`, `lualine`, `which-key`, `noice`, `snacks`, `yazi`.
- Доповнення: `blink.cmp` + `friendly-snippets`.

## Корисні команди

| Команда | Дія |
|---|---|
| `:Transparency on\|off\|toggle\|status` | Керування прозорістю (зберігається в `options.lua`) |
| `:FormatDisable[!]` / `:FormatEnable` | Вимкнути/увімкнути автоформатування (глобально або для буфера) |
| `:FormatTools` | Перевірити доступність зовнішніх форматувальників |
| `:Mason` | Менеджер LSP-серверів і інструментів |
| `:Lazy` | Менеджер плагінів |

## Клавіші (основне)

- `<leader>e` — провідник (Snacks Explorer), `<leader>E` — провідник з `~`.
- `<leader><space>` — розумний пошук; `<leader>ff` файли, `<leader>fg` grep,
  `<leader>fr` нещодавні, `<leader>fb` буфери, `<leader>fc` конфіг Neovim.
- `<leader>y` / `<leader>Y` — Yazi (каталог файла / робочий каталог).
- `<leader>bp` закріпити буфер, `<leader>bc` закрити буфер,
  `<leader>b1..b3` перехід за номером; `<Tab>` / `<S-Tab>` — цикл буферів.
- `<leader>lf` — форматувати код.
- `<leader>ca` дії з кодом, `<leader>rn` перейменувати символ,
  `<leader>ld` діагностика, `<leader>lk` signature help.
- `<leader>?` — підказка локальних клавіш (which-key).
- `jk` — вихід із режиму вставки; `<C-s>` — зберегти.

## Теми

Теми в `colors/` генеруються зовнішнім інструментом `themes_manager`
(файли позначені «не редагувати вручну»). Активна тема задається в
`init.lua`, палітра — у `lua/config/palette.lua`.
