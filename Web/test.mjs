// What the shared browser test (BBCGameKit/Web/test.mjs) needs to know about this game.
export default {
  // How far the ship must have moved, in the game's units.
  stepRight: 60, mouseRight: 200, stickRight: 100,
  // Before the ship is left to its fate, so that the game asks for initials.
  goodScore: 'webGame.game.test_set(0, 30000); webGame.game.test_set(1, 1)',
  // Every frame of the forty minutes: more ships, so that games last and reach later waves.
  keepGoing: 'if (i % 1500 === 0 && g.test_state(4) === 1) g.test_set(1, 5);',
};
