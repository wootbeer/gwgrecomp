// The game's high score tables, by index. The save keeps 102 of them from
// file offset 0x78 (RAM 0x8027ABE0), 0x30 bytes apart: ten scores divided by
// 25, then two flag words. Tables 2-75 are the planets in the order of the
// galaxy data (system by system, each system's planets in its own order):
// the game finds a planet's table as 2 + the planets of the systems before
// it + its place in its system (code at 0x8005E4E4). Names are the game's
// own text. Every other mode (Retro Evolved is mode 0) uses table 1; the
// multiplayer modes keep one score outside the tables, which isn't sent.
// Table 0 is the total of a profile's best on every planet (0x80061220 adds
// them up again after each game). Tables 76-101 are not written by the game as far as is known.
export const BOARD_COUNT = 102;

// board: [planet, system]
export const PLANETS = {
  2: ["CLAEIS", "Alpha"],
  3: ["TRAINER DUO", "Alpha"],
  4: ["TRAINER EIS", "Alpha"],
  5: ["BATEIS", "Beta"],
  6: ["SUREIS", "Beta"],
  7: ["CLADUO", "Beta"],
  8: ["MASEIS", "Beta"],
  9: ["ORBEIS", "Gamma"],
  10: ["BATDUO", "Gamma"],
  11: ["MINEIS", "Gamma"],
  12: ["VAREIS", "Gamma"],
  13: ["FLIEIS", "Gamma"],
  14: ["SURPENTE", "Delta"],
  15: ["BATTRIS", "Delta"],
  16: ["FLIDUO", "Delta"],
  17: ["ZOOEIS", "Delta"],
  18: ["MASDUO", "Delta"],
  19: ["CLATRIS", "Delta"],
  20: ["CLAHEX", "Epsilon"],
  21: ["BATTETRA", "Epsilon"],
  22: ["SURDUO", "Epsilon"],
  23: ["LOSEIS", "Epsilon"],
  24: ["MINDUO", "Epsilon"],
  25: ["VARDUO", "Epsilon"],
  26: ["ROCEIS", "Epsilon"],
  27: ["VIRDUO", "Zeta"],
  28: ["BATPENTE", "Zeta"],
  29: ["SURTRIS", "Zeta"],
  30: ["FLITRIS", "Zeta"],
  31: ["ZOODUO", "Zeta"],
  32: ["MASTRIS", "Zeta"],
  33: ["VARTRIS", "Zeta"],
  34: ["SURTETRA", "Eta"],
  35: ["BATHEX", "Eta"],
  36: ["VIREIS", "Eta"],
  37: ["CLATETRA", "Eta"],
  38: ["MASTETRA", "Eta"],
  39: ["MINTRIS", "Eta"],
  40: ["LOSDUO", "Eta"],
  41: ["FLITETRA", "Eta"],
  42: ["VARPENTE", "Theta"],
  43: ["BATHEPTA", "Theta"],
  44: ["CLAPENTE", "Theta"],
  45: ["ORBDUO", "Theta"],
  46: ["ROCDUO", "Theta"],
  47: ["FLIPENTE", "Theta"],
  48: ["POREIS", "Theta"],
  49: ["VARTETRA", "Theta"],
  50: ["LOSTRIS", "Theta"],
  51: ["FLIHEX", "Kappa"],
  52: ["ORBTRIS", "Kappa"],
  53: ["MASPENTE", "Kappa"],
  54: ["SURHEX", "Kappa"],
  55: ["LOSTETRA", "Kappa"],
  56: ["ROCTRIS", "Kappa"],
  57: ["ZOOTRIS", "Kappa"],
  58: ["VIRTRIS", "Kappa"],
  59: ["MASZEROTH", "Lambda"],
  60: ["PORZEROTH", "Lambda"],
  61: ["ORBZEROTH", "Lambda"],
  62: ["MINZEROTH", "Lambda"],
  63: ["CLAZEROTH", "Lambda"],
  64: ["FLIZEROTH", "Lambda"],
  65: ["ROCZEROTH", "Lambda"],
  66: ["BATAMA", "Co-op"],
  67: ["LOSAMA", "Co-op"],
  68: ["FLIAMA", "Co-op"],
  69: ["MINAMA", "Co-op"],
  70: ["ROCAMA", "Co-op"],
  71: ["ORBAMA", "Co-op"],
  72: ["SURAMA", "Co-op"],
  73: ["MASAMA", "Co-op"],
  74: ["VARAMA", "Co-op"],
  75: ["CLAAMA", "Co-op"],
};

// Boards that aren't planets, each shown under its own heading.
export const MODES = {
  0: "All planets (total)",
  1: "Retro Evolved",
};

export const SYSTEMS = [
  ...Object.values(MODES),
  ...new Set(Object.values(PLANETS).map(([, system]) => system)),
];

export function boardName(board) {
  if (MODES[board]) return MODES[board];
  const planet = PLANETS[board];
  return planet ? `${planet[0]} (${planet[1]})` : `Board ${board}`;
}

export function boardSystem(board) {
  return MODES[board] ?? PLANETS[board]?.[1] ?? "Other";
}
