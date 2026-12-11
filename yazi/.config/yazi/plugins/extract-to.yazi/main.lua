--- @since 26.9.1
-- Інтерактивний вибір папки призначення для розпакування архівів:
-- hovered-архів (або всі виділені) -> fzf-пікер папок -> 7z x -o<папка>

local sync_state = ya.sync(function()
	local archives = {}
	for _, f in pairs(cx.active.selected) do
		archives[#archives + 1] = tostring(f.url)
	end
	if #archives == 0 then
		local hovered = cx.active.current.hovered
		if hovered then
			archives[1] = tostring(hovered.url)
		end
	end
	return cx.active.current.cwd, archives
end)

local function notify(message, level)
	ya.notify({ title = "Extract", content = message, level = level or "info", timeout = 5 })
end

-- Список папок: підкаталоги поточної папки + домашні (глибина 3)
local function list_dirs(cwd)
	local chunks = {}
	for _, base in ipairs({ ".", os.getenv("HOME") or "" }) do
		if base ~= "" then
			local out = Command("fd"):arg({ "-td", "-d", "3", ".", base }):cwd(tostring(cwd)):output()
			if out and out.stdout then
				chunks[#chunks + 1] = out.stdout
			end
		end
	end
	return table.concat(chunks)
end

local function pick_dir(cwd, list)
	local child = Command("fzf")
		:arg({ "--prompt=Extract to: ", "--no-sort" })
		:cwd(tostring(cwd))
		:stdin(Command.PIPED)
		:stdout(Command.PIPED)
		:spawn()
	if not child then
		return nil
	end
	child:write_all(list)
	child:flush()
	local output = child:wait_with_output()
	if not output or not output.status.success then
		return nil -- зокрема 130 = Esc у fzf
	end
	local chosen = output.stdout:match("([^\r\n]+)")
	if not chosen then
		return nil
	end
	return chosen:gsub("^%s+", ""):gsub("%s+$", "")
end

return {
	entry = function(_, _)
		ya.emit("escape", { visual = true })

		local cwd, archives = sync_state()
		if #archives == 0 then
			notify("Немає архіву під курсором", "warn")
			return
		end

		local permit = ui.hide()
		local chosen = pick_dir(cwd, list_dirs(cwd))
		permit:drop()
		if not chosen or chosen == "" then
			return
		end

		local chosen_url = Url(chosen)
		local dest = chosen_url.is_absolute and tostring(chosen_url) or tostring(cwd:join(chosen_url))

		for _, archive in ipairs(archives) do
			local status, err = Command("7z"):arg({ "x", archive, "-o" .. dest }):cwd(tostring(cwd)):spawn():wait()
			if not status or not status.success then
				notify("Не вдалося розпакувати: " .. tostring(err), "error")
				return
			end
		end

		notify("Розпаковано у: " .. dest)
	end,
}
