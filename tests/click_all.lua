-- fire every script on every widget (twice, to also hit popups created by the first pass)
local errs, calls = {}, 0
for pass = 1, 2 do
  local snapshot = {}; for i, o in ipairs(allMocks) do snapshot[i] = o end
  for _, o in ipairs(snapshot) do
    for _, ev in ipairs({"OnShow","OnEnter","OnLeave","OnClick","OnTextChanged","OnMouseWheel","OnDragStart","OnDragStop"}) do
      local fn = o._scripts[ev]
      if fn then
        calls = calls + 1
        local ok, err = pcall(fn, o, ev == "OnTextChanged" and true or (ev == "OnMouseWheel" and -1 or "LeftButton"))
        if not ok then errs[#errs+1] = ev .. ": " .. tostring(err) end
      end
    end
  end
end
print("script calls: " .. calls .. ", errors: " .. #errs)
local seen = {}
for _, e in ipairs(errs) do if not seen[e] then seen[e] = true; print("  " .. e) end end
