# Orbit Cat wave

Inspect idle at 0. Find 右腕 and 右臂 · 柔性. Copy order and move the arm ID to the end (front). Use the actual wrist coordinates x,y and revision in this pseudocode.

```text
{version, ops: [
  {op:"derive", clip:"idle", frame:0, name:"wave", length:24},
  {op:"pin", clip:"wave", id:wrist, frame:0, position:[x,y]},
  {op:"pin", clip:"wave", id:wrist, frame:12, position:[x-36,y-90]},
  {op:"pin", clip:"wave", id:wrist, frame:24, position:[x,y]},
  {op:"order", clip:"wave", frame:0, value:order}
]}
```

Serialize to JSON. Apply to a new copy. Check wave at 0,12,24 via preview and inspect. If the arm does not pass in front of the jacket, adjust the middle target using the screenshot. Confirm the idle clip is still present and no wave loop differences remain.
