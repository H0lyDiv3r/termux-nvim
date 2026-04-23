vim.g.mapleader = " "
vim.g.maplocalleader = " "
vim.g.netrw_banner = 0
vim.g.netrw_liststyle = 3
vim.g.netrw_winsize = 30

vim.opt.number = true
vim.opt.relativenumber = false
vim.opt.signcolumn = "yes"
vim.opt.mouse = "a"
vim.opt.clipboard = "unnamedplus"
vim.opt.termguicolors = true
vim.opt.completeopt = { "menu", "menuone", "noselect" }
vim.opt.updatetime = 200

local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

local function on_attach(_, bufnr)
  local opts = { buffer = bufnr, silent = true }
  vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)
  vim.keymap.set("n", "gD", vim.lsp.buf.declaration, opts)
  vim.keymap.set("n", "gr", vim.lsp.buf.references, opts)
  vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
  vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)
  vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, opts)
end

local function find_go_root(path)
  local dir = vim.fn.fnamemodify(path, ":p:h")
  if dir == "" then
    return vim.fn.getcwd()
  end

  while dir and dir ~= "/" do
    if vim.loop.fs_stat(dir .. "/go.mod") or vim.loop.fs_stat(dir .. "/.git") then
      return dir
    end

    local parent = vim.fn.fnamemodify(dir, ":h")
    if parent == dir then
      break
    end
    dir = parent
  end

  return vim.fn.fnamemodify(path, ":p:h")
end

local function organize_go_imports(bufnr)
  local params = vim.lsp.util.make_range_params()
  params.context = { only = { "source.organizeImports" } }

  local responses = vim.lsp.buf_request_sync(bufnr, "textDocument/codeAction", params, 1000)
  for _, response in pairs(responses or {}) do
    for _, action in ipairs(response.result or {}) do
      if action.edit then
        vim.lsp.util.apply_workspace_edit(action.edit, "utf-8")
      end
      if action.command then
        vim.lsp.buf.execute_command(action.command)
      end
    end
  end
end

local function start_gopls(bufnr)
  if vim.fn.executable("gopls") ~= 1 then
    return
  end

  local root_dir = find_go_root(vim.api.nvim_buf_get_name(bufnr))
  for _, client in ipairs(vim.lsp.get_active_clients()) do
    if client.name == "gopls" and client.config.root_dir == root_dir then
      vim.lsp.buf_attach_client(bufnr, client.id)
      return
    end
  end

  local client_id = vim.lsp.start_client({
    name = "gopls",
    cmd = { "gopls" },
    root_dir = root_dir,
    on_attach = on_attach,
    capabilities = require("cmp_nvim_lsp").default_capabilities(),
    settings = {
      gopls = {
        completeUnimported = true,
        usePlaceholders = true,
        staticcheck = true,
        analyses = {
          unusedparams = true,
          nilness = true,
          unusedwrite = true,
        },
      },
    },
  })

  if client_id then
    vim.lsp.buf_attach_client(bufnr, client_id)
  end
end

require("lazy").setup({
  {
    "hrsh7th/nvim-cmp",
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
    },
    config = function()
      local cmp = require("cmp")
      cmp.setup({
        mapping = cmp.mapping.preset.insert({
          ["<C-Space>"] = cmp.mapping.complete(),
          ["<CR>"] = cmp.mapping.confirm({ select = true }),
          ["<Tab>"] = cmp.mapping(function(fallback)
            if cmp.visible() then
              cmp.select_next_item()
            else
              fallback()
            end
          end, { "i", "s" }),
          ["<S-Tab>"] = cmp.mapping(function(fallback)
            if cmp.visible() then
              cmp.select_prev_item()
            else
              fallback()
            end
          end, { "i", "s" }),
        }),
        sources = {
          { name = "nvim_lsp" },
          { name = "buffer" },
          { name = "path" },
        },
      })
    end,
  },
  {
    "mfussenegger/nvim-lint",
    config = function()
      local lint = require("lint")
      if vim.fn.executable("staticcheck") == 1 then
        lint.linters_by_ft = {
          go = { "staticcheck" },
        }
      end

      vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "InsertLeave" }, {
        callback = function()
          if vim.bo.filetype == "go" then
            lint.try_lint()
          end
        end,
      })
    end,
  },
  {
    "kylechui/nvim-surround",
    version = "*",
    config = function()
      require("nvim-surround").setup({})
    end,
  },
}, {
  checker = {
    enabled = true,
  },
  install = {
    colorscheme = { "habamax" },
  },
})

if pcall(require, "catppuccin") then
  require("catppuccin").setup({
    flavour = "mocha",
  })
  vim.cmd.colorscheme("catppuccin")
else
  vim.cmd.colorscheme("habamax")
end

vim.diagnostic.config({
  virtual_text = true,
  signs = true,
  underline = true,
  update_in_insert = false,
  float = { border = "rounded" },
})

vim.api.nvim_create_autocmd("FileType", {
  pattern = "go",
  callback = function(args)
    start_gopls(args.buf)
  end,
})

vim.keymap.set("n", "<leader>e", function()
  vim.cmd("Lexplore")
end, { silent = true, desc = "Toggle tree" })

vim.api.nvim_create_autocmd("BufWritePre", {
  pattern = "*.go",
  callback = function(args)
    organize_go_imports(args.buf)
    vim.lsp.buf.format({ bufnr = args.buf, async = false, timeout_ms = 1500 })
  end,
})

vim.keymap.set("n", "<leader>f", function()
  local bufnr = vim.api.nvim_get_current_buf()
  organize_go_imports(bufnr)
  vim.lsp.buf.format({ bufnr = bufnr, async = false, timeout_ms = 1500 })
end, { silent = true, desc = "Format buffer" })
