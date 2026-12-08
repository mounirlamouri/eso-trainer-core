-- Minimal assertion helpers shared by the test files.
TEST_PASSED = 0

local function fmt(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

function check(cond, msg)
    if not cond then error("check failed: " .. (msg or "?"), 2) end
    TEST_PASSED = TEST_PASSED + 1
end

function eq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", msg or "eq", fmt(expected), fmt(actual)), 2)
    end
    TEST_PASSED = TEST_PASSED + 1
end

function near(actual, expected, tol, msg)
    if type(actual) ~= "number" or math.abs(actual - expected) > (tol or 1e-6) then
        error(string.format("%s: expected ~%s, got %s", msg or "near", fmt(expected), fmt(actual)), 2)
    end
    TEST_PASSED = TEST_PASSED + 1
end

-- XP table helper: rank r starts at (r - 1) * step cumulative XP.
function linearRanks(maxRank, step)
    local t = {}
    for r = 1, maxRank do t[r] = (r - 1) * step end
    return t
end
