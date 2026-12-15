// The game's high score tables, by index: the save keeps 102 of them (ten
// scores each, stored divided by 25) from file offset 0x78, 0x30 bytes apart.
// Which table belongs to which planet is being mapped by playing each one;
// unmapped tables show as "Board N". See README.md, "Boards".
export const BOARD_COUNT = 102;

export const BOARD_NAMES = {
  4: "Trainer EIS",
};

export function boardName(board) {
  return BOARD_NAMES[board] ?? `Board ${board}`;
}
