local imported, flutter_tools = pcall(require, "flutter-tools")
if (not imported) then
  return
end

flutter_tools.setup({
  debugger = {
    enabled = true,
    run_via_dap = true,
  },
  lsp = {
    settings = {
      showTodos = true,
      renameFilesWithClasses = "always",
      completeFunctionCalls = true,
      enableSnippets = true,
      updateImportsOnRename = true,
      analysisExcludedFolders = {
        "build/**",
      },
    },
  },
})

-- The build ships assets/seed/<flavor>/, which `make fetch` downloads and checks against
-- content.lock (a no-op when the pinned seeds are already there).
local function fetch_seeds()
  local result = os.execute("make fetch")
  if result == false or (type(result) == "number" and result ~= 0) then
    vim.notify("make fetch failed", vim.log.levels.ERROR)
  end
end

flutter_tools.setup_project({
  {
    name = "Development",
    flavor = "dev",
    target = "lib/main.dart",
    pre_run_callback = fetch_seeds,
  },
  {
    name = "Production",
    flavor = "prod",
    target = "lib/main.dart",
    pre_run_callback = fetch_seeds,
  },
  {
    name = "Development (PROFILE)",
    flutter_mode = "profile",
    flavor = "dev",
    target = "lib/main.dart",
    pre_run_callback = fetch_seeds,
  },
  {
    name = "Production (PROFILE)",
    flutter_mode = "profile",
    flavor = "prod",
    target = "lib/main.dart",
    pre_run_callback = fetch_seeds,
  },
})
