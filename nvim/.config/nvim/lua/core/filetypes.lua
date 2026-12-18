-- Типи файлів
-- Додаткові розпізнавання, яких немає у стандартному runtime Neovim.

vim.filetype.add({
	extension = {
		conf = "setupconf",
	},

	filename = {
		[".gitlab-ci.yml"] = "yaml.gitlab",
		[".gitlab-ci.yaml"] = "yaml.gitlab",
		["docker-compose.yml"] = "yaml.docker-compose",
		["docker-compose.yaml"] = "yaml.docker-compose",
		["compose.yml"] = "yaml.docker-compose",
		["compose.yaml"] = "yaml.docker-compose",
		["values.yaml"] = "yaml.helm-values",
	},

	pattern = {
		["docker%-compose%..*%.ya?ml"] = "yaml.docker-compose",
		["compose%..*%.ya?ml"] = "yaml.docker-compose",
		["values%-.*%.ya?ml"] = "yaml.helm-values",
		[".*%.gitlab/ci/.*%.ya?ml"] = "yaml.gitlab",
	},
})
