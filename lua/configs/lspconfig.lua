require("nvchad.configs.lspconfig").defaults()

-- Keep NvChad's diagnostic signs, with persisted control over inline messages.
require("diagnostic_virtual_text").apply()

-- TypeScript 7+ (Go port, formerly previewed as tsgo) provides native LSP via `tsc`
vim.lsp.config("yamlls", {
  filetypes = { "yaml", "yaml.docker-compose", "yaml.gitlab", "yaml.helm-values" },
  settings = {
    yaml = {
      format = { enable = true },
      schemas = {
        ["https://json.schemastore.org/github-workflow.json"] = "/.github/workflows/*",
        ["https://raw.githubusercontent.com/compose-spec/compose-spec/master/schema/compose-spec.json"] = {
          "compose.yaml",
          "compose.yml",
          "compose.*.yaml",
          "compose.*.yml",
          "docker-compose.yaml",
          "docker-compose.yml",
          "docker-compose.*.yaml",
          "docker-compose.*.yml",
        },
        kubernetes = {
          "**/k8s/**/*.yaml",
          "**/k8s/**/*.yml",
          "**/kubernetes/**/*.yaml",
          "**/kubernetes/**/*.yml",
          "**/*deployment*.yaml",
          "**/*deployment*.yml",
          "**/*service*.yaml",
          "**/*service*.yml",
          "**/*configmap*.yaml",
          "**/*configmap*.yml",
          "**/*secret*.yaml",
          "**/*secret*.yml",
          "**/*ingress*.yaml",
          "**/*ingress*.yml",
          "**/*pod*.yaml",
          "**/*pod*.yml",
        },
      },
    },
  },
})

-- sqlls provides SQL completions and diagnostics. A project .sqllsrc.json can
-- add a PostgreSQL connection for table and column completions.
vim.lsp.config("sqlls", {
  root_markers = { ".sqllsrc.json", ".git" },
})

local servers = {
  "html",
  "cssls",
  "tsc",
  "pyright",
  "sourcekit",
  "taplo",
  "dockerls",
  "docker_compose_language_service",
  "yamlls",
  "sqlls",
}
vim.lsp.enable(servers)

-- read :h vim.lsp.config for changing options of lsp servers
