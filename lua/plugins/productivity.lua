return {
  {
    "wintermute-cell/gitignore.nvim",
    cmd = "Gitignore",
    config = function()
      require "gitignore"
    end,
  },

  {
    "numToStr/Comment.nvim",
    event = "VeryLazy",
    opts = {
      mappings = {
        basic = true,
        extra = false,
      },
    },
  },

  {
    "folke/todo-comments.nvim",
    event = { "BufReadPost", "BufNewFile" },
    dependencies = { "nvim-lua/plenary.nvim" },
    opts = {},
  },

  {
    "mistricky/codesnap.nvim",
    tag = "v2.1.1",
    keys = {
      { "<leader>cs", ":<C-u>CodeSnap<CR>", mode = "x", desc = "Copy code screenshot" },
    },
    config = function()
      local theme_dir = vim.fn.stdpath "cache" .. "/codesnap-themes"
      local theme_path = theme_dir .. "/nvchad-active.tmTheme"

      local function xml_escape(value)
        return tostring(value):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
      end

      local function write_active_theme()
        local ok, palette = pcall(function()
          local base46 = require "base46"
          return {
            base_16 = base46.get_theme_tb "base_16",
            base_30 = base46.get_theme_tb "base_30",
          }
        end)
        if not ok or type(palette) ~= "table" then
          return
        end

        local base_16 = palette.base_16 or {}
        local base_30 = palette.base_30 or {}
        local colors = {
          background = base_16.base00 or "#1e1e2e",
          foreground = base_16.base05 or "#cdd6f4",
          comment = base_16.base03 or "#6c7086",
          red = base_16.base08 or "#f38ba8",
          orange = base_16.base09 or "#fab387",
          yellow = base_16.base0A or "#f9e2af",
          green = base_16.base0B or "#a6e3a1",
          cyan = base_16.base0C or "#94e2d5",
          blue = base_16.base0D or "#89b4fa",
          purple = base_16.base0E or "#cba6f7",
          brown = base_16.base0F or "#f2cdcd",
        }
        local background = {
          start = { x = 0, y = 0 },
          ["end"] = { x = "max", y = "max" },
          stops = {
            { position = 0, color = base_30.blue or colors.blue },
            { position = 0.5, color = base_30.purple or colors.purple },
            { position = 1, color = base_30.teal or colors.cyan },
          },
        }

        local groups = {
          { "comment", colors.comment, true },
          { "keyword, storage", colors.purple },
          { "entity.name.function, support.function", colors.blue },
          { "string", colors.green },
          { "constant.numeric, constant.language", colors.orange },
          { "entity.name.type, entity.name.class", colors.yellow },
          { "variable", colors.red },
          { "support.type, variable.other.property", colors.cyan },
          { "invalid, invalid.deprecated", colors.brown },
        }

        local settings = {
          "<dict><key>settings</key><dict><key>background</key><string>"
            .. xml_escape(colors.background)
            .. "</string><key>foreground</key><string>"
            .. xml_escape(colors.foreground)
            .. "</string><key>caret</key><string>"
            .. xml_escape(colors.foreground)
            .. "</string></dict></dict>",
        }
        for _, group in ipairs(groups) do
          settings[#settings + 1] = "<dict><key>scope</key><string>"
            .. group[1]
            .. "</string><key>settings</key><dict><key>foreground</key><string>"
            .. xml_escape(group[2])
            .. "</string>"
            .. (group[3] and "<key>fontStyle</key><string>italic</string>" or "")
            .. "</dict></dict>"
        end

        vim.fn.mkdir(theme_dir, "p")
        local file = io.open(theme_path, "w")
        if file then
          file:write(
            '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>name</key>'
              .. "<string>nvchad-active</string><key>settings</key><array>"
              .. table.concat(settings)
              .. "</array></dict></plist>"
          )
          file:close()
        end
        return background
      end

      local active_background = write_active_theme()
      local group = vim.api.nvim_create_augroup("codesnap-active-theme", { clear = true })
      vim.api.nvim_create_autocmd("User", {
        group = group,
        pattern = "NvThemeReload",
        callback = function()
          local background = write_active_theme()
          if background then
            require("codesnap").setup { snapshot_config = { background = background } }
          end
        end,
      })

      require("codesnap").setup {
        show_line_number = false,
        snapshot_config = {
          theme = "nvchad-active",
          themes_folders = { theme_dir },
          background = active_background,
          watermark = { content = "lohit-dev" },
          code_config = {
            font_family = "Maple Mono NF",
            breadcrumbs = { enable = false },
          },
        },
      }
    end,
  },

  {
    "ahmedkhalf/project.nvim",
    lazy = false,
    dependencies = { "nvim-telescope/telescope.nvim" },
    config = function()
      require("project_nvim").setup {
        detection_methods = { "lsp", "pattern" },
        patterns = {
          ".git",
          ".hg",
          ".svn",
          "Makefile",
          "justfile",
          "package.json",
          "package-lock.json",
          "pnpm-lock.yaml",
          "pnpm-workspace.yaml",
          "yarn.lock",
          "bun.lock",
          "bun.lockb",
          "tsconfig.json",
          "jsconfig.json",
          "deno.json",
          "deno.jsonc",
          "go.mod",
          "Cargo.toml",
          "pyproject.toml",
          "requirements.txt",
          "Pipfile",
          "poetry.lock",
          "setup.py",
          "composer.json",
          "Gemfile",
          "mix.exs",
          "rebar.config",
          "build.zig",
          "CMakeLists.txt",
        },
        silent_chdir = true,
      }

      -- Load the extension after telescope itself is ready.
      -- Using VimEnter ensures all plugins (including telescope) have
      -- finished their own setup before we register the extension.
      vim.api.nvim_create_autocmd("VimEnter", {
        once = true,
        callback = function()
          local ok, telescope = pcall(require, "telescope")
          if ok then
            telescope.load_extension "projects"
          end
        end,
      })
    end,
  },

  {
    "stevearc/dressing.nvim",
    opts = {},
  },

  {
    "axelvc/template-string.nvim",
    ft = { "html", "javascript", "javascriptreact", "typescript", "typescriptreact" },
    dependencies = { "nvim-treesitter/nvim-treesitter" },
    opts = {
      filetypes = { "html", "javascript", "javascriptreact", "typescript", "typescriptreact" },
      remove_template_string = true,
      restore_quotes = { normal = [[']], jsx = [["]] },
    },
  },
}
