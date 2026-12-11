return {
  'neovim/nvim-lspconfig',
  version = '2.4.0',
  dependencies = {
    { 'williamboman/mason.nvim', config = true }, -- NOTE: Must be loaded before dependants
    'williamboman/mason-lspconfig.nvim',
    'WhoIsSethDaniel/mason-tool-installer.nvim',
    { 'j-hui/fidget.nvim', opts = {} },
    { 'folke/neodev.nvim', opts = {} },
  },
  config = function()
    vim.api.nvim_create_autocmd('LspAttach', {
      group = vim.api.nvim_create_augroup('kickstart-lsp-attach', { clear = true }),
      callback = function(event)
        local client = vim.lsp.get_client_by_id(event.data.client_id)
        local filename = vim.api.nvim_buf_get_name(event.buf)
        local file_extension = filename:match '%.([^.]+)$'
        if client and file_extension == 'dart' then
          require('flutter-tools.lsp').attach()
        end

        if client and client:supports_method('textDocument/documentColor') and vim.lsp.document_color then
          -- nvim 0.12 takes a filter table; 0.11 took a plain bufnr.
          if not pcall(vim.lsp.document_color.enable, true, { bufnr = event.buf }, { style = 'virtual' }) then
            pcall(vim.lsp.document_color.enable, true, event.buf, { style = 'virtual' })
          end
        end

        local map = function(keys, func, desc)
          vim.keymap.set('n', keys, func, { buffer = event.buf, desc = 'LSP: ' .. desc })
        end

        --  To jump back, press <C-t>.
        map('gd', require('telescope.builtin').lsp_definitions, '[G]oto [D]efinition')

        map('gr', require('telescope.builtin').lsp_references, '[G]oto [R]eferences')
        map('gI', require('telescope.builtin').lsp_implementations, '[G]oto [I]mplementation')

        map('<leader>D', require('telescope.builtin').lsp_type_definitions, 'Type [D]efinition')
        map('<leader>ds', require('telescope.builtin').lsp_document_symbols, '[D]ocument [S]ymbols')
        map('<leader>ws', require('telescope.builtin').lsp_dynamic_workspace_symbols, '[W]orkspace [S]ymbols')
        map('<leader>rn', vim.lsp.buf.rename, '[R]e[n]ame')
        map('<leader>ca', vim.lsp.buf.code_action, '[C]ode [A]ction')
        map('K', vim.lsp.buf.hover, 'Hover Documentation')
        map('gD', vim.lsp.buf.declaration, '[G]oto [D]eclaration')
        if client and client.server_capabilities.documentHighlightProvider then
          local highlight_augroup = vim.api.nvim_create_augroup('kickstart-lsp-highlight', { clear = false })
          vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
            buffer = event.buf,
            group = highlight_augroup,
            callback = vim.lsp.buf.document_highlight,
          })

          vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
            buffer = event.buf,
            group = highlight_augroup,
            callback = vim.lsp.buf.clear_references,
          })

          vim.api.nvim_create_autocmd('LspDetach', {
            group = vim.api.nvim_create_augroup('kickstart-lsp-detach', { clear = true }),
            callback = function(event2)
              vim.lsp.buf.clear_references()
              vim.api.nvim_clear_autocmds { group = 'kickstart-lsp-highlight', buffer = event2.buf }
            end,
          })
        end

        if client and client.server_capabilities.inlayHintProvider and vim.lsp.inlay_hint then
          map('<leader>th', function()
            vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
          end, '[T]oggle Inlay [H]ints')
        end
      end,
    })

    -- Expert: official Elixir LSP (successor of Lexical). Installed via Mason.
    vim.lsp.config('expert', {
      cmd = { 'expert', '--stdio' },
      root_markers = { 'mix.exs', '.git' },
      filetypes = { 'elixir', 'eelixir', 'heex' },
    })
    vim.lsp.enable 'expert'

    local capabilities = vim.lsp.protocol.make_client_capabilities()
    capabilities = vim.tbl_deep_extend('force', capabilities, require('blink.cmp').get_lsp_capabilities())
    local servers = {
      clangd = {},
      gopls = {
        filetypes = { 'go', 'gomod', 'gowork', 'gotmpl' },
      },
      ts_query_ls = {
        filetypes = { 'query', 'scm' },
      },
      jsonls = {},
      docker_compose_language_service = {},
      marksman = {},
      bashls = {},
      vue_ls = {},
      vtsls = {},
      tailwindcss = {},
      emmet_ls = {
        -- Restrict to web filetypes so it doesn't pollute others
        filetypes = { 'css', 'scss', 'html', 'javascriptreact', 'typescriptreact', 'vue', 'svelte' },
        init_options = {
          html = {
            options = {
              -- For JSX/TSX, use `className` instead of `class`
              ['jsx.enabled'] = true,
            },
          },
        },
      },
      kotlin_language_server = {
        filetypes = { 'kotlin' },
        root_dir = function(fname)
          local dir = vim.fs.dirname(fname)
          local repo = vim.fs.root(dir, { '.git' })
          if repo and fname:find('/packages/[^/]+/android/') and vim.uv.fs_stat(repo .. '/mobile/android/settings.gradle') then
            return repo .. '/mobile/android'
          end
          return vim.fs.root(dir, { 'settings.gradle', 'settings.gradle.kts' })
            or vim.fs.root(dir, { 'build.gradle', 'build.gradle.kts', 'pom.xml', 'build.xml' })
            or vim.fs.root(dir, { '.git' })
            or dir
        end,
        on_new_config = function(new_config, root_dir)
          new_config.init_options = { storagePath = root_dir }
        end,
      },

      lua_ls = {
        settings = {
          Lua = {
            runtime = {
              version = 'LuaJIT',
            },
            diagnostics = {
              globals = {
                'vim',
                'require',
              },
            },
            workspace = {
              library = vim.api.nvim_get_runtime_file('', true),
            },
            telemetry = {
              enable = false,
            },
          },
        },
      },
    }

    -- Configure lsp for support Swift language
    -- Loads the Swift lsp from inside Xcode, so it is not managed by mason
    require('lspconfig').sourcekit.setup {
      cmd = {
        '/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/sourcekit-lsp',
      },
      -- c/cpp intentionally left to clangd
      filetypes = { 'swift', 'objc', 'objcpp' },
      root_dir = function(filename, _)
        local util = require 'lspconfig.util'

        return util.root_pattern 'buildServer.json'(filename)
          or util.root_pattern('*.xcodeproj', '*.xcworkspace')(filename)
          or util.root_pattern 'Package.swift'(filename)
          or util.find_git_ancestor(filename)
      end,
      capabilities = vim.tbl_deep_extend('force', {}, capabilities, {
        workspace = {
          didChangeWatchedFiles = {
            dynamicRegistration = true,
          },
        },
      }),
    }

    require('mason').setup()

    local ensure_installed = vim.tbl_keys(servers or {})
    vim.list_extend(ensure_installed, {
      'stylua', -- Used to format Lua code
    })
    require('mason-tool-installer').setup { ensure_installed = ensure_installed }

    require('mason-lspconfig').setup {
      automatic_installation = true,
      -- mason-lspconfig v2 enables every installed server automatically.
      -- `ts_ls` and `vtsls` would both attach to TS/JS buffers, which duplicates
      -- results for requests merged across clients (e.g. telescope `gr`).
      -- `vue_ls` is enabled explicitly in lua/config/lsp.lua alongside vtsls.
      -- `expert`/`lexical` are handled manually above; auto-enabling starts a second client.
      automatic_enable = {
        exclude = { 'ts_ls', 'vetur', 'volar', 'lexical', 'expert' },
      },
      handlers = {
        function(server_name)
          local server = servers[server_name] or {}
          server.capabilities = vim.tbl_deep_extend('force', {}, capabilities, server.capabilities or {})
          require('lspconfig')[server_name].setup(server)
        end,
      },
    }
  end,
}
