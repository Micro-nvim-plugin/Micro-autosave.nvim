local M = {}

-- Define default configurations
local default_config = {
	events = { "InsertLeave", "TextChanged" },
	exclude_ext = { "md", "txt", "log" },
	delay = 1000,
}

-- Store active timers for each buffer
local timers = {}
-- Global toggle state
local enabled = true

function M.setup(opts)
	opts = opts or {}
	local config = vim.tbl_deep_extend("force", default_config, opts)
	local group = vim.api.nvim_create_augroup("MicroAutoSave", { clear = true })

	-- Core save logic separated into a utility function for reuse
	local function do_save(buf)
		-- Strictly check if the buffer is valid, modified, modifiable, and NOT read-only
		if
			vim.api.nvim_buf_is_valid(buf)
			and vim.bo[buf].modified
			and vim.bo[buf].modifiable
			and not vim.bo[buf].readonly
		then
			vim.api.nvim_buf_call(buf, function()
				vim.cmd("silent! write")
			end)
		end
	end

	-- Main auto-save trigger with debounce
	vim.api.nvim_create_autocmd(config.events, {
		group = group,
		pattern = "*",
		callback = function(args)
			if not enabled then
				return
			end

			local buf = args.buf
			local filepath = vim.api.nvim_buf_get_name(buf)

			if filepath == "" or vim.bo[buf].buftype ~= "" then
				return
			end

			local ext = vim.fn.fnamemodify(filepath, ":e")
			for _, excluded in ipairs(config.exclude_ext) do
				if ext == excluded then
					return
				end
			end

			if not vim.bo[buf].modified then
				return
			end

			if timers[buf] then
				timers[buf]:stop()
				timers[buf]:close()
				timers[buf] = nil
			end

			timers[buf] = vim.loop.new_timer()
			timers[buf]:start(
				config.delay,
				0,
				vim.schedule_wrap(function()
					if timers[buf] then
						timers[buf]:stop()
						timers[buf]:close()
						timers[buf] = nil
					end
					do_save(buf)
				end)
			)
		end,
	})

	-- Flush immediately: Bypass the delay if user leaves the buffer or exits Neovim
	vim.api.nvim_create_autocmd({ "BufLeave", "FocusLost", "VimLeavePre" }, {
		group = group,
		pattern = "*",
		callback = function(args)
			if not enabled then
				return
			end
			local buf = args.buf
			if timers[buf] then
				-- Kill the timer and save immediately
				timers[buf]:stop()
				timers[buf]:close()
				timers[buf] = nil
				do_save(buf)
			end
		end,
	})

	-- Provide a user command to toggle the feature on the fly
	vim.api.nvim_create_user_command("MicroAutoSaveToggle", function()
		enabled = not enabled
		print("Micro-auto-save is now " .. (enabled and "ON" or "OFF"))
	end, {})
end

-- Also expose the toggle function to the Lua API
function M.toggle()
	enabled = not enabled
	print("Micro-auto-save is now " .. (enabled and "ON" or "OFF"))
end

return M
