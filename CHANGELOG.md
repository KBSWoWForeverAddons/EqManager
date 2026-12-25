# Changelog

## [v1.20.0] - 2026-12-24

### Added
- **Active While rules for partial sets**: Configure a single declarative rule per partial set (Mount, PvP, Location, and Biome conditions) using the new **Active While...** button in Set Settings. EqManager automatically equips the set when all conditions match and unequips it when they no longer match.

### Fixed
- Preserved `Active While` rules when re-saving a set's equipment with **Save set**.
- Guarded `Active While` UI controls and skipped state lookups when no rules are configured.
