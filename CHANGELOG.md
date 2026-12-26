# Changelog

## [v1.20.1] - 2026-12-25

### Fixed
- Preserve set options when saving equipment and keep partial sets from serving as their own fallback.
- Preserve existing sets when importing legacy data with matching set names.
- Make event, rule, and zone-picker dialogs movable and allow bag windows to come forward. Close event and rule dialogs when leaving their tabs.

### Development
- Add Linux deployment and packaging for WoW Forever, with post-commit and CI coverage.

## [v1.20.0] - 2026-12-24

### Added
- **Active While rules for partial sets**: Configure a single declarative rule per partial set (Mount, PvP, Location, and Biome conditions) using the new **Active While...** button in Set Settings. EqManager automatically equips the set when all conditions match and unequips it when they no longer match.

### Fixed
- Preserved `Active While` rules when re-saving a set's equipment with **Save set**.
- Guarded `Active While` UI controls and skipped state lookups when no rules are configured.
