-- The chat lines for what was bought and what was taken from the bank (board "Capital notice and chat reports").
--
--   Report.Items(rows) -> "17 × [Arcane Powder], 2 of 5 × [Rune of Portals]"   rows { { id, units, want } }
--   Report.Bought(rows, cost) / Report.Took(rows) / Report.Low(low) -> the line, or nil when there is nothing to say
local _, ns = ...
local L = ns.L

local Report = {}
ns.Report = Report

function Report.Items(rows)
  local parts = {}
  for _, r in ipairs(rows) do
    if r.units > 0 then
      local link = ns.Items.Link(r.id)
      if r.partial and r.units < r.want then
        parts[#parts + 1] = L["%d of %d × %s"]:format(r.units, r.want, link)
      else
        parts[#parts + 1] = L["%d × %s"]:format(r.units, link)
      end
    end
  end
  return table.concat(parts, ", ")
end

local function partial(rows, why)
  for _, r in ipairs(rows) do
    if r.partial == why then
      return true
    end
  end
  return false
end

-- the items a row could get none of, as links
local function none(rows, why)
  local parts = {}
  for _, r in ipairs(rows) do
    if r.partial == why and r.units == 0 then
      parts[#parts + 1] = ns.Items.Link(r.id)
    end
  end
  return table.concat(parts, ", ")
end

function Report.Bought(rows, cost)
  local items = Report.Items(rows)
  if items == "" then
    if partial(rows, "gold") then
      return L["not enough gold for %s."]:format(none(rows, "gold"))
    elseif partial(rows, "refused") then
      return L["the vendor did not sell %s. Open it again."]:format(none(rows, "refused"))
    end
    return nil
  end
  local line = L["bought %s for %s"]:format(items, ns.Kit.Money(cost))
  if partial(rows, "gold") then
    return line .. L[": not enough gold for the rest."]
  elseif partial(rows, "stock") then
    return line .. L[": the vendor has no more."]
  elseif partial(rows, "refused") then
    return line .. L[": the vendor did not sell the rest. Open it again for what is missing."]
  end
  return line .. "."
end

function Report.Took(rows)
  local items = Report.Items(rows)
  if items == "" then
    if partial(rows, "bags") then
      return L["your bags are full: nothing taken from the bank."]
    end
    return nil
  end
  local line = L["took %s from the bank"]:format(items)
  if partial(rows, "bags") then
    return line .. L[": your bags are full."]
  end
  return line .. "."
end

-- low: Stock.Low's list. plain: names in brackets without links (for the on-screen line, which cannot be clicked)
function Report.Low(low, plain)
  local parts = {}
  for _, l in ipairs(low) do
    local name = plain and ("[" .. (ns.Items.Name(l.entry.id)) .. "]") or ns.Items.Link(l.entry.id)
    parts[#parts + 1] = ("%s %d/%d"):format(name, l.have, l.entry.keep)
  end
  if #parts == 0 then
    return nil
  end
  return L["low on %s"]:format(table.concat(parts, ", "))
end
