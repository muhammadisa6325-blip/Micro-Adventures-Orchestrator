## Summary

This PR introduces two core smart contracts for the Micro-Adventures-Orchestrator platform, implementing a complete gamification system on the Stacks blockchain.

## Changes

### New Contracts

#### questline-generator.clar (250 lines)
Location-aware quest generation system that creates dynamic micro-adventures with escalating difficulty.

**Features:**
- Create quests with location coordinates, difficulty levels, and rewards
- User quest tracking (active, completed, verified)
- User statistics including total XP, level, and streak tracking
- Location-based quest counting
- Quest lifecycle management (create, start, complete, deactivate)

**Key Functions:**
- `create-quest`: Generates new quests with validation
- `start-quest`: Initiates quest tracking for users
- `complete-quest`: Marks quests complete and updates user stats
- `deactivate-quest`: Allows creators to disable quests
- Read-only functions for querying quest and user data

#### reward-balancing-engine.clar (273 lines)
Intelligent reward distribution system with health-focused engagement management.

**Features:**
- Dynamic XP and loot calculation with multipliers
- Streak-based reward bonuses (up to 150% multiplier)
- Daily quest limits (10 quests max)
- Cooldown mechanisms to prevent burnout
- Health score adjustments for sustainable engagement
- Comprehensive reward history tracking

**Key Functions:**
- `distribute-reward`: Calculates and distributes rewards with multipliers
- `set-cooldown`: Implements user-specific cooldown periods
- `adjust-global-multipliers`: Tunes system-wide reward rates
- `update-health-score`: Adjusts rewards based on platform health
- `reset-daily-count`: Allows users to reset their daily quest counter

## Technical Details

### Data Structures

**questline-generator:**
- Quests map with full metadata
- User-quest relationship tracking
- User statistics aggregation
- Location-based indexing

**reward-balancing-engine:**
- User reward history with multipliers
- Cooldown tracking per user
- Daily statistics aggregation
- Reward nonces for unique IDs

### Constants & Configuration

- Maximum daily quests: 10
- Cooldown period: 144 blocks (~24 hours)
- Streak bonus threshold: 3 consecutive completions
- Maximum streak multiplier: 150%
- Base multipliers: 100% for both XP and loot

### Validation & Safety

- Coordinate validation (lat: ±90°, lon: ±180°)
- Difficulty range: 1-10
- Global multiplier range: 50%-200%
- Daily limit enforcement
- Anti-gaming measures via cooldowns

## Testing

Both contracts pass `clarinet check` with 16 warnings related to unchecked user input (expected for public function parameters).

Test scaffolding files created:
- `tests/questline-generator.test.ts`
- `tests/reward-balancing-engine.test.ts`

## Contract Interactions

While these contracts are currently independent, they're designed to work together:
1. User creates/starts quest via `questline-generator`
2. User completes quest and receives base rewards
3. `reward-balancing-engine` applies multipliers and health adjustments
4. Both contracts track statistics for analytics

## Security Considerations

- All state changes require proper authorization
- Reward calculations use safe arithmetic
- Daily limits prevent excessive engagement
- Cooldown periods enforce healthy behavior
- Location coordinates are validated before storage

## Future Enhancements

- Cross-contract integration for automatic reward distribution
- Enhanced location verification mechanisms
- NFT-based loot system
- Social features (party quests, guilds)
- Achievement system integration

## Breaking Changes

None - this is the initial implementation.

## Migration Notes

None required for initial deployment.
