import re
# The times of the island test, from the log of xcodebuild, then what was recorded in that time.
text = open("build/logs/ui-tests.log", errors="ignore").read()
spans = re.findall(r"testTheRestOfAWorkoutOutsideTheApp\]. started.*?Start Test at [0-9-]+ ([0-9:.]+).*?. (passed|failed) \(([0-9.]+) s", text, re.S)
print("SPANS", spans)
def seconds(t):
    h, m, s = t.split(":"); return int(h) * 3600 + int(m) * 60 + float(s)
lines = open("build/stream.log", errors="ignore").read().splitlines()
for start, result, length in spans[:1]:
    a = seconds(start); n = 0
    for line in lines:
        m = re.match(r"[0-9-]+ ([0-9:.]+) ", line)
        if "launchservices" in line or "BacklightServ" in line or "BSMach" in line or "xpc.trans" in line or "CFBundle" in line or "User Defaults" in line: continue
        if m and a + 5 <= seconds(m[1]) <= a + 36 and n < 4000:
            n += 1; print("WLOG", line[11:430])
