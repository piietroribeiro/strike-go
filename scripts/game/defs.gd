class_name Defs
extends RefCounted
## Enums e tempos compartilhados do modo Bomba.

enum Phase {WAITING, FREEZE, LIVE, PLANTED, ROUND_END, MATCH_END}
enum BombMode {CARRIED, DROPPED, PLANTED, DEFUSED, EXPLODED}

const FREEZE_TIME := 6.0
const ROUND_TIME := 105.0
const BUY_TIME := 12.0  # segundos de compra apos o fim do congelamento
const BOMB_TIME := 35.0
const PLANT_TIME := 3.0
const DEFUSE_TIME := 5.0
const END_TIME := 5.0
const BOMB_RADIUS := 10.0
