# Design system

Direction: restrained violet optical glass over OLED/obsidian surfaces, readable everyday conversations. Reference artwork supplied in the conversation remains the visual target; it is not yet integrated or newly generated.

| Token | Value |
|---|---|
| OLED | #000000 |
| Obsidian | #08070D |
| Surface | #100B1A |
| Amethyst | #8B5CF6 |
| Electric Purple | #A855F7 |
| Lavender | #C4B5FD |
| Foreground | #F7F5FF |
| Secondary | #91899F |

Legacy Palette.emerald/LinearGradient.emerald identifiers are compatibility aliases now containing violet colors. Rename in a dedicated migration. Native system tabs replace the unfinished custom tab switcher. Current controls use SF Symbols and existing Lucide paths. Glass uses system materials; native Liquid Glass-specific APIs are not implemented. Body text must migrate to Dynamic Type; current legacy fixed sizes remain a known accessibility gap. Reduce Motion is respected for chat scrolling and existing ambient animation startup; runtime preference changes and complete Low Power handling need work. Hit targets should be at least 44pt. Original icon/illustration/wallpaper generation is deferred until the functional baseline is validated.
