local util = require("lspconfig/util")

local eslint_root = util.root_pattern(
  "eslint.config.js",
  "eslint.config.mjs",
  "eslint.config.cjs",
  "eslint.config.ts",
  "eslint.config.mts",
  "eslint.config.cts",
  ".eslintrc",
  ".eslintrc.js",
  ".eslintrc.cjs",
  ".eslintrc.json",
  ".eslintrc.yaml",
  ".eslintrc.yml"
)

local function get_eslint_root(bufnr, on_dir)
  local root = eslint_root(vim.api.nvim_buf_get_name(bufnr))
  local filetype = vim.bo[bufnr].filetype
  if not root and filetype ~= "markdown" and filetype ~= "markdown.mdx" then
    root = vim.fs.root(bufnr, ".git")
  end

  if root then
    on_dir(root)
  end
end

-- Start after LazyVim's pre-write hook so Conform tracks changes from the saved buffer.
local function format_eslint(bufnr)
  local saving = vim.fn.expand("<abuf>") == tostring(bufnr)
  vim.schedule(function()
    if not vim.api.nvim_buf_is_loaded(bufnr) or (saving and vim.bo[bufnr].modified) then
      return
    end

    vim.api.nvim_buf_call(bufnr, function()
      require("conform").format({
        bufnr = bufnr,
        async = true,
        name = "eslint",
        lsp_format = "first",
      }, function(err, edited)
        if saving and not err and edited then
          vim.api.nvim_buf_call(bufnr, function()
            vim.cmd("silent noautocmd update")
          end)
        end
      end)
    end)
  end)
end

-- A deno.json alone may only configure dependency downloads. Nested lockfiles can still use the workspace SDK.
local function typescript_project(bufnr)
  local deno_root = vim.fs.root(bufnr, { "deno.json", "deno.jsonc" })
  local deno_lock_root = vim.fs.root(bufnr, { "deno.lock" })

  if deno_lock_root and (not deno_root or #deno_lock_root >= #deno_root) then
    return
  end

  local filename = vim.api.nvim_buf_get_name(bufnr)
  local workspace = vim.fs.root(bufnr, {
    { "pnpm-workspace.yaml", ".git" },
    { "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "bun.lock" },
  })
  for dir in vim.fs.parents(filename) do
    local sdk = vim.uv.fs_realpath(dir .. "/node_modules/typescript")
    if sdk then
      local shared = workspace and sdk == vim.uv.fs_realpath(workspace .. "/node_modules/typescript")
      local server = vim.uv.fs_stat(sdk .. "/lib/tsserver.js") and "vtsls" or "tsc"
      return server, shared and workspace or dir
    end
    if dir == workspace then
      break
    end
  end
  return "tsc", workspace or vim.fs.dirname(filename)
end

local function typescript_root(server)
  return function(bufnr, on_dir)
    local selected, root = typescript_project(bufnr)
    if selected == server then
      on_dir(root)
    end
  end
end

local function start_tsc(dispatchers, config)
  local compiler = config.root_dir .. "/node_modules/typescript/bin/tsc"
  if vim.fn.executable(compiler) == 0 then
    compiler = vim.env.MASON .. "/bin/tsc"
  end
  return vim.lsp.rpc.start({ compiler, "--lsp", "--stdio" }, dispatchers)
end

return {
  {
    "stevearc/conform.nvim",
    optional = true,
    opts = {
      formatters = {
        oxfmt = { require_cwd = true },
      },
    },
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        tsc = {
          cmd = start_tsc,
          root_dir = typescript_root("tsc"),
        },
        vtsls = {
          enabled = true,
          root_dir = typescript_root("vtsls"),
          settings = {
            vtsls = { autoUseWorkspaceTsdk = true },
            typescript = {
              preferGoToSourceDefinition = true,
            },
            javascript = {
              preferGoToSourceDefinition = true,
            },
          },
        },
        emmet_language_server = {
          filetypes = {
            "html",

            "css",
            "scss",

            "javascript",
            "typescript",

            "javascriptreact",
            "typescriptreact",

            "svelte",
          },
        },
        eslint = { root_dir = get_eslint_root },
        gopls = {
          settings = {
            gopls = {
              semanticTokens = true,
              completeUnimported = true,
              usePlaceholders = true,
              analyses = {
                unusedparams = true,
              },
            },
          },
        },
      },
      setup = {
        gopls = function()
          -- workaround for gopls not supporting semantictokensprovider
          -- https://github.com/golang/go/issues/54531#issuecomment-1464982242
          require("snacks").util.lsp.on(function(_, client)
            if client.name == "gopls" then
              if not client.server_capabilities.semanticTokensProvider then
                local semantic = client.config.capabilities.textDocument.semanticTokens

                if semantic ~= nil then
                  client.server_capabilities.semanticTokensProvider = {
                    full = true,
                    legend = {
                      tokenTypes = semantic.tokenTypes,
                      tokenModifiers = semantic.tokenModifiers,
                    },
                    range = true,
                  }
                end
              end
            end
          end)
          -- end workaround
        end,
        eslint = function(_, opts)
          opts.filetypes = vim.list_extend(
            vim.deepcopy(opts.filetypes or vim.lsp.config.eslint.filetypes),
            { "markdown", "markdown.mdx" }
          )

          LazyVim.format.register(LazyVim.lsp.formatter({
            name = "ESLint + Conform",
            priority = 250,
            filter = "eslint",
            format = format_eslint,
          }))
        end,
      },
    },
  },
}
