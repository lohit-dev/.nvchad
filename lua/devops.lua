local M = {}

local dockerfile_templates = {
  ["Node.js"] = {
    "FROM node:22-alpine",
    "WORKDIR /app",
    "COPY package*.json ./",
    "RUN npm ci",
    "COPY . .",
    'EXPOSE 3000',
    'CMD ["npm", "start"]',
  },
  Python = {
    "FROM python:3.13-slim",
    "WORKDIR /app",
    "COPY requirements.txt ./",
    "RUN pip install --no-cache-dir -r requirements.txt",
    "COPY . .",
    'EXPOSE 8000',
    'CMD ["python", "-m", "http.server", "8000"]',
  },
  Go = {
    "FROM golang:1.25-alpine AS build",
    "WORKDIR /src",
    "COPY . .",
    "RUN go build -o /app ./...",
    "FROM alpine:latest",
    "COPY --from=build /app /app",
    'CMD ["/app"]',
  },
  Rust = {
    "FROM rust:1.88-alpine AS build",
    "WORKDIR /src",
    "COPY . .",
    "RUN cargo build --release",
    "FROM alpine:latest",
    "COPY --from=build /src/target/release/app /app",
    'CMD ["/app"]',
  },
  Java = {
    "FROM eclipse-temurin:21-jdk AS build",
    "WORKDIR /src",
    "COPY . .",
    "RUN ./mvnw -q package -DskipTests",
    "FROM eclipse-temurin:21-jre",
    "WORKDIR /app",
    "COPY --from=build /src/target/*.jar app.jar",
    'CMD ["java", "-jar", "app.jar"]',
  },
}

local function open_new_file(name, lines)
  local path = vim.fn.getcwd() .. "/" .. name
  if vim.fn.filereadable(path) == 1 then
    vim.cmd("edit " .. vim.fn.fnameescape(path))
    vim.notify(name .. " already exists; opened it without changing its contents", vim.log.levels.INFO)
    return false
  end

  vim.cmd("edit " .. vim.fn.fnameescape(path))
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.modified = true
  return true
end

function M.dockerfile()
  local languages = vim.tbl_keys(dockerfile_templates)
  table.sort(languages)
  vim.ui.select(languages, { prompt = "Dockerfile starter:" }, function(choice)
    if choice then
      open_new_file("Dockerfile", dockerfile_templates[choice])
    end
  end)
end

function M.compose()
  local lines = {
    "services:",
    "  app:",
    "    # Search Docker Hub with <leader>di",
    "    image:",
    '    ports: ["8080:8080"]',
    "    restart: unless-stopped",
  }
  if open_new_file("compose.yaml", lines) then
    vim.api.nvim_win_set_cursor(0, { 4, 10 })
  end
end

local function repository_finder(on_error)
  local finder = { generation = 0 }

  function finder:_find(prompt, process_result, process_complete)
    self.generation = self.generation + 1
    local generation = self.generation
    if self.job then
      self.job:kill(15)
      self.job = nil
    end

    local query = vim.trim(prompt or "")
    query = query:match "^([^:]+):" or query
    query = vim.trim(query)
    if query == "" then
      process_complete()
      return
    end

    self.job = vim.system({
      "curl",
      "--fail",
      "--silent",
      "--show-error",
      "--get",
      "--data-urlencode",
      "query=" .. query,
      "--data-urlencode",
      "page_size=50",
      "https://hub.docker.com/v2/search/repositories/",
    }, { text = true }, function(result)
      vim.schedule(function()
        if generation ~= self.generation then
          return
        end
        self.job = nil
        if result.code ~= 0 then
          local message = vim.trim(result.stderr or "")
          on_error(message ~= "" and message or "Docker Hub repository search failed")
          process_complete()
          return
        end

        local decoded, payload = pcall(vim.json.decode, result.stdout or "")
        if not decoded or type(payload) ~= "table" or type(payload.results) ~= "table" then
          on_error("Docker Hub returned an invalid repository search response")
          process_complete()
          return
        end

        for index, repository in ipairs(payload.results) do
          local full_name = repository.name or repository.repo_name
          if full_name then
            local namespace = repository.namespace
            local repo = full_name
            local name_namespace, name_repo = full_name:match "^([^/]+)/(.+)$"
            if name_namespace and name_repo then
              namespace = namespace or name_namespace
              repo = name_repo
            end
            local official = repository.is_official == true or namespace == "library"
            local image_name
            if official then
              image_name = repo
            elseif namespace then
              image_name = namespace .. "/" .. repo
            else
              image_name = full_name
            end
            local description = repository.description or repository.short_description or ""
            local entry = {
              value = image_name,
              display = string.format(
                "%s%-38s ★ %-5s %s",
                official and "[Official] " or "",
                image_name,
                repository.star_count or 0,
                description
              ),
              ordinal = image_name .. " " .. description,
              is_official = official,
              index = index,
            }
            if process_result(entry) then
              return
            end
          end
        end
        process_complete()
      end)
    end)
  end

  function finder:close()
    self.generation = self.generation + 1
    if self.job then
      self.job:kill(15)
      self.job = nil
    end
  end

  return setmetatable(finder, {
    __call = function(self, prompt, process_result, process_complete)
      self:_find(prompt, process_result, process_complete)
    end,
  })
end

local function insert_image_reference(target_buf, target_row, image)
  if not vim.api.nvim_buf_is_valid(target_buf) then
    return
  end
  local row = math.min(target_row, vim.api.nvim_buf_line_count(target_buf) - 1)
  local current = vim.api.nvim_buf_get_lines(target_buf, row, row + 1, false)[1] or ""
  local indent = current:match "^(%s*)" or ""
  local replacement = indent .. "image: " .. image
  if current:match "^%s*image:%s*" then
    vim.api.nvim_buf_set_lines(target_buf, row, row + 1, false, { replacement })
  else
    vim.api.nvim_buf_set_lines(target_buf, row, row, false, { replacement })
  end
  vim.api.nvim_set_current_buf(target_buf)
  vim.api.nvim_win_set_cursor(0, { row + 1, #replacement })
end

local function tag_descending(left, right)
  local function tokenize(tag)
    local tokens, index = {}, 1
    tag = tag:lower()
    while index <= #tag do
      local is_digit = tag:sub(index, index):match("%d") ~= nil
      local finish = index
      while finish < #tag and (tag:sub(finish + 1, finish + 1):match("%d") ~= nil) == is_digit do
        finish = finish + 1
      end
      local value = tag:sub(index, finish)
      tokens[#tokens + 1] = is_digit and tonumber(value) or value
      index = finish + 1
    end
    return tokens
  end

  local a, b = tokenize(left), tokenize(right)
  for index = 1, math.max(#a, #b) do
    local x, y = a[index], b[index]
    if x == nil then
      return false
    elseif y == nil then
      return true
    elseif x ~= y then
      if type(x) ~= type(y) then
        return type(x) == "number"
      elseif type(x) == "number" then
        return x > y
      end
      return tostring(x) > tostring(y)
    end
  end
  return left > right
end

local function open_tag_picker(repository, tag_query, target_buf, target_row)
  local namespace, repo = repository:match "^([^/]+)/(.+)$"
  if not namespace then
    namespace, repo = "library", repository
  end
  local repository_path = namespace .. "/" .. repo
  local image_name = namespace == "library" and repo or repository_path
  local endpoint = "https://hub.docker.com/v2/repositories/" .. repository_path .. "/tags/"
  local tags, seen, next_url = {}, {}, nil
  local picker, page_job
  local loading, exhausted = false, false
  local query = vim.trim(tag_query or ""):lower()
  local open_picker

  local function as_entries()
    local names = vim.tbl_keys(seen)
    table.sort(names, tag_descending)
    local entries = {}
    for _, tag in ipairs(names) do
      entries[#entries + 1] = { value = image_name .. ":" .. tag, display = tag, ordinal = tag }
    end
    return entries
  end

  local function new_finder(entries)
    return require("telescope.finders").new_table {
      results = entries,
      entry_maker = function(entry)
        return entry
      end,
    }
  end

  local function refresh_picker()
    if picker and vim.api.nvim_buf_is_valid(picker.prompt_bufnr) then
      picker:refresh(new_finder(as_entries()), { reset_prompt = false })
    end
  end

  local function fetch_page()
    if loading or exhausted then
      return
    end
    loading = true
    local args
    if next_url then
      args = { "curl", "--fail", "--silent", "--show-error", "--max-time", "20", next_url }
    else
      args = {
        "curl", "--fail", "--silent", "--show-error", "--max-time", "20", "--get",
        "--data-urlencode", "page_size=100", "--data-urlencode", "ordering=last_updated",
        endpoint,
      }
    end
    page_job = vim.system(args, { text = true }, function(result)
      vim.schedule(function()
        loading = false
        page_job = nil
        if result.code ~= 0 then
          local message = vim.trim(result.stderr or "")
          vim.notify(message ~= "" and message or "Could not load Docker image tags", vim.log.levels.ERROR)
          exhausted = true
          return
        end

        local decoded, payload = pcall(vim.json.decode, result.stdout or "")
        if not decoded or type(payload) ~= "table" or type(payload.results) ~= "table" then
          vim.notify("Docker Hub returned an invalid tag page", vim.log.levels.ERROR)
          exhausted = true
          return
        end
        for _, item in ipairs(payload.results) do
          if type(item.name) == "string" and not seen[item.name] then
            seen[item.name] = true
            tags[#tags + 1] = item.name
          end
        end
        next_url = type(payload.next) == "string" and payload.next or nil
        if next_url and next_url:sub(1, 1) == "/" then
          next_url = "https://hub.docker.com" .. next_url
        end
        exhausted = next_url == nil

        if picker then
          refresh_picker()
        elseif query == "" or (function()
          for _, tag in ipairs(tags) do
            if tag:lower():find(query, 1, true) then
              return true
            end
          end
          return exhausted
        end)() then
          if #tags == 0 then
            vim.notify("No tags found for " .. repository, vim.log.levels.INFO)
            return
          end
          open_picker()
        else
          fetch_page()
        end
      end)
    end)
  end

  open_picker = function()
    local pickers = require "telescope.pickers"
    local conf = require("telescope.config").values
    local actions = require "telescope.actions"
    local action_state = require "telescope.actions.state"
    local function maybe_load_more(prompt_bufnr)
      if exhausted or loading then
        return
      end
      local current_picker = action_state.get_current_picker(prompt_bufnr)
      if current_picker and current_picker.manager:num_results() - current_picker:get_selection_row() <= 6 then
        fetch_page()
      end
    end
    picker = pickers
      .new {
        selection_strategy = "row",
        prompt_title = "Tags for " .. image_name .. (exhausted and " (all pages)" or " (scroll for more)"),
        default_text = tag_query or "",
        finder = new_finder(as_entries()),
        sorter = conf.generic_sorter {},
        previewer = false,
        attach_mappings = function(prompt_bufnr, map)
          actions.select_default:replace(function()
            local entry = action_state.get_selected_entry()
            actions.close(prompt_bufnr)
            if entry then
              insert_image_reference(target_buf, target_row, entry.value)
            end
          end)
          local function move_next()
            actions.move_selection_next(prompt_bufnr)
            maybe_load_more(prompt_bufnr)
          end
          map("i", "<C-n>", move_next)
          map("i", "<Down>", move_next)
          map("n", "j", move_next)
          map("n", "<Down>", move_next)
          return true
        end,
      }
      :find()
  end

  fetch_page()
end

function M.search_docker_images()
  if vim.fn.executable "curl" ~= 1 then
    vim.notify("curl was not found in PATH; it is needed to search Docker Hub", vim.log.levels.ERROR)
    return
  end

  local ok, pickers = pcall(require, "telescope.pickers")
  if not ok then
    vim.notify("Telescope is not available", vim.log.levels.ERROR)
    return
  end

  local target_buf = vim.api.nvim_get_current_buf()
  local target_row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local conf = require("telescope.config").values
  local sorter = conf.generic_sorter {}
  local score_entry = sorter.scoring_function
  sorter.scoring_function = function(self, prompt, line, entry, ...)
    local score = score_entry(self, prompt, line, entry, ...)
    if score == nil or score < 0 then
      return score
    end
    if entry and entry.is_official then
      return math.max(0, score - 1)
    end
    return score + 1
  end
  local actions = require "telescope.actions"
  local action_state = require "telescope.actions.state"

  pickers
    .new({}, {
      prompt_title = "Search Docker Hub images (type name[:tag])",
      finder = repository_finder(function(message)
        vim.notify(message, vim.log.levels.ERROR)
      end),
      sorter = sorter,
      previewer = false,
      initial_mode = "insert",
      attach_mappings = function(prompt_bufnr)
        actions.select_default:replace(function()
          local entry = action_state.get_selected_entry()
          local query = action_state.get_current_line()
          actions.close(prompt_bufnr)
          if not entry then
            return
          end
          local _, tag_query = query:match "^([^:]+):?(.*)$"
          open_tag_picker(entry.value, tag_query, target_buf, target_row)
        end)
        return true
      end,
    })
    :find()
end

vim.api.nvim_create_user_command("Dockerfile", M.dockerfile, { desc = "Create a Dockerfile starter" })
vim.api.nvim_create_user_command("Compose", M.compose, { desc = "Create a Docker Compose starter" })
vim.api.nvim_create_user_command("DockerImageSearch", M.search_docker_images, { desc = "Search Docker Hub images" })

return M
