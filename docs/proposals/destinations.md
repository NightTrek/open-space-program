# Selecting body targets from a navigation edition

**Pending human review.** This proposal covers destination ordering, suggested bodies and the identity carried by a picker. It adds no body, depth, range, transfer or launch limits. The [destination list](../../core/astrodynamics/destinations.gd) reads a validated [navigation context](navigation-frames.md) and a home key. It leaves the world catalogue, navigation frames, rendering and saves unchanged.

```gdscript
const Destinations = preload("res://core/astrodynamics/destinations.gd")

var menu := Destinations.new(frames, home_key)
if menu.ok:
    var suggested_id := menu.suggested(primary_id)
    var destination_key := menu.key(suggested_id)
```

## Order and suggestion

Visit the home body and its descendants first, then the remaining branches, then the system root. Each branch uses depth-first order with the parent before its children. The context supplies sibling order by body ID. A home deep inside a branch appears once. If the root itself is home, it appears once at the beginning. The traversal uses an explicit stack and never calls an ephemeris provider.

For the existing home key this gives Vela, Skein, Orra, Star. From home, suggest its first direct child when one exists. Otherwise suggest home, including when the current primary is unknown or home has no children. Listing a body does not imply it has a launch surface, a bounded trajectory or a feasible transfer.

## Identity

| Query | Result |
| --- | --- |
| `ok`, `reason` | Readiness and any failure. A rejected context keeps its original diagnostic. Missing or foreign homes yield no destinations. |
| `home_id`, `root_id` | Local string IDs for this edition, empty on failure. |
| `ids()`, `keys()` | Fresh arrays in matching order. Each key contains `system_id`, integer `version` and string `body_id`. |
| `has(value)`, `key(value)` | Recognize a local string ID and resolve it to a detached key. An integer flight index or unknown value returns false and an empty dictionary. |
| `id(identity)` | Validate a full key through the context. Return its local ID or an empty string. |
| `label(value)` | A display caption using the atlas capitalization convention. An unknown value gives an empty string. |

Keep body metadata as strings and flight metadata as integers when the picker mixes the two. A body called `"peer-0"` or `"0"` is distinct from flight index `0`. Keep that type distinction when storing the current selection. A menu position, formatted label or parsed prefix cannot identify a target reliably. For cross-edition exchange use the full key.

Run `python3 tools/check.py --suite destinations --phase-timeout 0`. The [checks](../../tests/astrodynamics/destinations.gd) cover the existing order, synthetic catalogues with equal physical parameters, typed metadata, JSON key round trips, unavailable or multiple roots, invalid home keys and caller mutations. A 4,097-body chain and a parent with 513 direct children exercise depth and width independently. Those sizes are test fixtures.
