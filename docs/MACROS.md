# Macro cookbook

Every line here goes straight into an in-game macro. Nothing else is needed.

## Setting a job up from scratch

```
1  wear your idle gear      /vgear save idle
2  wear your TP gear        /vgear save tp over idle
3  wear your WS gear        /vgear save ws over tp
4  wear your fast cast      /vgear save precast over idle
```

Four macros, once, and the job is done.

## Per-weaponskill exceptions

```
/vgear save ws.sturmwind over ws
/vgear save ws.savage blade over ws
```

Only the slots that differ from `ws` are stored, so these are usually two or
three slots each.

## A build switch on one macro button

```
/vgear cycle offense
```

with, beforehand:

```
/vgear mode offense normal
/vgear mode offense acc
wear the accuracy set → /vgear save tp:acc over tp
```

## Editing without taking anything off

```
/vgear set tp back Cerberus Mantle
/vgear add tp back Amemet Mantle +1     (fallback if the first is gone)
/vgear clear tp back
```

## Conditional sets

Same `/vgear save`, just a longer name. The set only applies while every token
after a colon is true.

```
/vgear save tp:hp25            below 25% HP
/vgear save idle:moving        while moving
/vgear save ws:tp3000          at a full TP bar
/vgear save tp:sub-nin         only on /NIN
/vgear save ws.rampage:acc:tp3000
```

`/vgear tokens` tells you what is true this second.

## Common macro-bar bindings

| macro | line |
| --- | --- |
| open the panel | `/vgear hud` |
| show me why | `/vgear why` |
| what is true now | `/vgear tokens` |
| re-assert gear now | `/vgear refresh` |
| pause everything | `/vgear auto off` |
| resume | `/vgear auto on` |
| freeze my weapon | `/vgear lock main` |
| strip for a cutscene shot | `/vgear naked` |
| manual set on a button | `/vgear equip midcast.cure iv` |

## A weaponskill macro that does not rely on interception

If you would rather be explicit than automatic, this works with `/vgear auto off`:

```
/vgear equip ws.sturmwind
/ws "Sturmwind" <t>
/wait 3
/vgear equip tp
```

The automatic path exists so you never have to write this.
