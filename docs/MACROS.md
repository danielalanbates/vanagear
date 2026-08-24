# Macro cookbook

Every line here goes straight into an in-game macro. Nothing else is needed.

## Setting a job up from scratch

```
1  wear your idle gear      /vg save idle
2  wear your TP gear        /vg save tp over idle
3  wear your WS gear        /vg save ws over tp
4  wear your fast cast      /vg save precast over idle
```

Four macros, once, and the job is done.

## Per-weaponskill exceptions

```
/vg save ws.sturmwind over ws
/vg save ws.savage blade over ws
```

Only the slots that differ from `ws` are stored, so these are usually two or
three slots each.

## A build switch on one macro button

```
/vg cycle offense
```

with, beforehand:

```
/vg mode offense normal
/vg mode offense acc
wear the accuracy set → /vg save tp:acc over tp
```

## Editing without taking anything off

```
/vg set tp back Cerberus Mantle
/vg add tp back Amemet Mantle +1     (fallback if the first is gone)
/vg clear tp back
```

## Common macro-bar bindings

| macro | line |
| --- | --- |
| open the panel | `/vg hud` |
| show me why | `/vg why` |
| re-assert gear now | `/vg refresh` |
| pause everything | `/vg auto off` |
| resume | `/vg auto on` |
| freeze my weapon | `/vg lock main` |
| strip for a cutscene shot | `/vg naked` |
| manual set on a button | `/vg equip midcast.cure iv` |

## A weaponskill macro that does not rely on interception

If you would rather be explicit than automatic, this works with `/vg auto off`:

```
/vg equip ws.sturmwind
/ws "Sturmwind" <t>
/wait 3
/vg equip tp
```

The automatic path exists so you never have to write this.
