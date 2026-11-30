# Changelog

All notable changes to Noise & Pollution Display are recorded here. The
format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
the mod uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html). The
mod's `revision` in `mod.json` is MAJOR * 10000 + MINOR * 100 + PATCH.

## [Unreleased]

## [1.2.0] - 2026-12-01

### Added
- Stations: the same noise and pollution card in the station window, at the
  top, right under the notifications. It shows the emission of the station;
  when several stations are grouped into one window, their emissions are
  added up. Stations without any emission (street stops, an industry's
  loading station) show no card.
- Read-only commands for the remote probe (`inspect`, `kinds`): for an
  industry, depot, warehouse or station, which entities the card reads,
  each emitter's values, the totals, and whether the card shows and why.
  See docs/probe.md.

### Changed
- The summary and the description in every language name stations too,
  with the game's own word for a station in each language.

## [1.1.0] - 2026-11-30

### Added
- Warehouses: the same noise and pollution card in the warehouse window,
  above the stocks. It shows the warehouse's own emission, which follows how
  full its stocks are; parts that a mod adds to the warehouse's
  construction (e.g. a station) are not added to it.

### Changed
- The summary and the description in every language name warehouses too.
- Renamed to Noise & Pollution Display, since it now covers depots and
  warehouses too. The mod's name is the same English name in every language.

## [1.0.1] - 2026-11-22

### Changed
- The mod's name in the game's mod list and on mod.io is now English only:
  "Industry Pollution Display" instead of the English and Japanese names
  together. The summary keeps its Japanese, the description keeps its
  section in every language, and the in-game texts are unchanged.

## [1.0.0] - 2026-11-18

### Added
- First public release (published with `revision` 1, before the mod was
  versioned). A card with the current noise and pollution in the windows of
  industries, depots and maintenance buildings, using the game's own noise
  and pollution card and rounding.
- Industries: the total of every emitting part of the industry's
  construction, so it changes with production and greenification; the card
  sits between the production rules and the boosters.
- Depots and maintenance buildings: the building's own emission, which
  follows its maintenance pool usage; the card sits under the maintenance
  pool.
- A building that emits nothing at all shows no card. Nothing is logged
  while the mod works; a failed read shows no card and logs one
  `[IPD] emission read failed: ...` line per distinct error.
- Texts in the game's 13 languages. GUI only: no save data is changed, no
  base file is replaced and there are no dependencies.
