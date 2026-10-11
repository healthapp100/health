# Design system: "paper and pine"

A calm, printed-feeling interface for people managing a long-term health condition. It should
look like it was designed by a person for a purpose, not generated from a template.

## Principles

1. **Type and rules, not boxes.** Structure comes from hairlines, spacing and typography. Avoid
   stacks of separate tinted cards. Group related rows in one `RuledList`.
2. **Numbers are the hero.** Vitals, doses and lab values are set large in the serif, with
   tabular figures, and the unit small beside them.
3. **One accent, used sparingly.** Pine green for actions. Turmeric only for "look here": the
   active-tab tick, the keyboard focus ring, a pending status dot. Never decorative.
4. **No bubbles.** No icon inside a coloured circle, no gradient, no glow, no emoji, no
   illustration of a person. Icons are plain and small, and only where they aid scanning.
5. **Quiet motion.** Short fades and rises from `Motion` tokens. Everything checks
   `Motion.reduce(context)`. Hover, focus and press states exist on every tappable surface.
6. **Plain human copy.** See below.

## Tokens (lib/core/theme/app_theme.dart)

- Colours: `Palette.of(context)` gives `paper, raised, sunken, ink, inkMuted, hairline, pine,
  pineSoft, turmeric, turmericSoft, brick, moss, sky`. Never use `Colors.*` or hex literals in
  feature code. `Theme.of(context).colorScheme` is also wired to these.
- Type: headings and numerals are Fraunces (`displaySmall`, `headlineMedium`, `titleLarge`);
  interface text is Hanken Grotesk (`titleSmall`, `bodyMedium`, `labelLarge`). Do not set
  `fontSize` or `fontFamily` by hand; pick a text style. Use `Overline(...)` for small
  uppercase labels.
- Shape: 12px for blocks, 10px for buttons and fields, 6px for tags. Borders are 1px hairlines.
  No elevation or shadows anywhere.
- Space: 4 / 8 / 12 / 16 / 20 / 24 / 32. Screen gutter 20 on phones.

## Components (lib/core/widgets/design_system.dart)

`PageHeader` (tab roots and full pages, includes the pulse line), `PulseLine` (signature motif),
`AppCard` / `HoverSurface` (clickable blocks with hover, focus ring, press), `RuledList` +
`RuledRow` (grouped rows), `SectionHeader`, `MetricSummaryCard`, `StatusChip`,
`ActionableEmptyState` / `EmptyState` / `ErrorState` / `LoadingState`, `Skeleton*`,
`AnimatedListEntry`, `AnimatedConfirmButton`, `Wordmark` (lib/core/brand.dart).

## Layout

- Wrap page bodies in `ResponsiveContent`. On wide windows use two columns where it helps
  (list and detail, or metrics beside the schedule) rather than a stretched single column.
- Tab roots do not use an `AppBar`; they start with `PageHeader`. Pushed screens use the themed
  `AppBar` with a short title.
- Bottom sheets: title in `titleLarge`, fields 12px apart, one full-width primary button last.
  The drag handle comes from the theme.
- One filled (primary) button per screen. Secondary is outlined. Tertiary is a text button.
  Destructive actions are outlined or text in `brick` and always confirm.

## Copy

- Sentence case. Short. Say what happened and what to do next.
- No em dashes, no exclamation marks, no "Oops", no emoji, no filler such as "Welcome back!",
  "Let's get started", "Great news" or "Awesome".
- Prefer the concrete verb: "Book a visit", "Add a reading", "Cancel visit". Not "Submit".
- Errors: "Could not save the reading. Check your connection and try again." Never show raw
  exception text. Use `humanizeError` or a written sentence.
- Empty states say what will appear here and offer the one action that fills it.
- Medical content always keeps its disclaimer.

## Accessibility

- Touch targets at least 48x48. Labels on every icon-only button. Colour never stands alone
  (`StatusChip` always carries words). Text follows the OS scale and is never clamped.
- Contrast: ink on paper is above 12:1; muted ink above 4.5:1. Keep it that way.
