-- Want and Pass from players without Kitted, typed in raid chat, say or a whisper (the Guide's Loot). Pure.
--   Chat.Parse(text, count) -> { [n] = "want" | "pass" }, or nil when the text is not a loot command
--     "!w" / "!want"            want every item offered
--     "!w 2" / "!w 1 3" "!w 1,3" want those items (numbers as the offer lists them)
--     "!p" / "!pass", "!p 2"    pass, the same way
--   Chat.Announce(items) -> { line, ... }  the loot master's lines in raid chat: "1 [link] 50 GP" each, then how
--     to answer. items = { { n, link, gp } }
local _, ns = ...

local Chat = {}
ns.Chat = Chat

local WORDS = { w = "want", want = "want", need = "want", p = "pass", pass = "pass" }

function Chat.Parse(text, count)
  if type(text) ~= "string" then
    return nil
  end
  local word, rest = text:lower():match("^%s*!(%a+)(.*)$")
  local answer = word and WORDS[word]
  if not answer then
    return nil
  end
  local out, any = {}, false
  for n in rest:gmatch("%d+") do
    n = tonumber(n)
    if n >= 1 and n <= count then
      out[n], any = answer, true
    end
  end
  if not any then
    if rest:match("%d") then
      return nil -- only numbers that are not offered
    end
    for n = 1, count do
      out[n] = answer
    end
  end
  return out
end

Chat.MAX_LINE = 250

function Chat.Announce(items)
  local lines, line = {}, ""
  for _, it in ipairs(items) do
    local part = ("%d %s %d GP"):format(it.n, it.link, it.gp)
    if line ~= "" and #line + #part + 3 > Chat.MAX_LINE then
      lines[#lines + 1] = line
      line = ""
    end
    line = line == "" and part or (line .. " \194\183 " .. part)
  end
  if line ~= "" then
    lines[#lines + 1] = line
  end
  lines[#lines + 1] = "Without Kitted? Type !w and the numbers you want (!w 1 3), or !p to pass."
  return lines
end
