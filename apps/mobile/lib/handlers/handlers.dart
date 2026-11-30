import 'package:flutter/painting.dart';

import 'handler.dart';

// The seam for the handler data. The voice and personality branch
// (claude/agent-personality-voice-b7f2c2) is writing the full line pools,
// 8 or more per rung, keyed by these ids. Swap the `lines` here for its
// pools when it lands; nothing else needs to change.

/// Every handler on the picker: two spies, then one per other genre. All
/// original, with no films, books, games or real clubs.
const handlers = [juniper, hale, orla, gafferMoss, oldBramble];

Handler handlerById(String? id) =>
    handlers.firstWhere((h) => h.id == id, orElse: () => juniper);

/// Dry and unflappable. Juniper's id is the pack's, `spy`.
const juniper = Handler(
  id: 'spy',
  name: 'Juniper',
  pack: 'spy',
  packName: 'Spy',
  address: 'Agent',
  tagline:
      'Dry, unflappable, has run a hundred agents from a room with no '
      'windows.',
  callLabel: 'Secure line',
  color: Color(0xFF2F6F5E),
  voice: HandlerVoice(rate: 0.47, pitch: 0.88),
  lines: HandlerLines({
    LineRung.checkIn: [
      'Juniper here. Operation {codename} is live. When can you slot it in?',
      'Slow day at the desk, Agent. When are you doing {codename}?',
      'Juniper. {codename} is on the board. Name a time and I will hold you to it.',
    ],
    LineRung.slot: [
      'Slot time, Agent. {objective}. Moving now?',
      'This is the time you picked. {codename} starts now.',
      'Your window is open, Agent. {objective}.',
    ],
    LineRung.nudge: [
      'Window is narrowing on {codename}. Last safe moment is {time}.',
      'Agent. {codename} is still open. {time} is the line. Copy?',
      'The clock is getting ideas. {codename} by {time}.',
      '{objective}. {time}.',
      'Go now, Agent.',
    ],
    LineRung.finalCall: [
      'Final call. {codename}. Pick up, Agent.',
      'Juniper. {codename}. Now.',
      'Agent. Pick up.',
    ],
    LineRung.callBack: [
      'Line dropped and {codename} is still open. Calling you back.',
      'Juniper again. We were not finished.',
      'Back on the line, Agent. {codename}.',
    ],
    LineRung.debrief: [
      'Clean op. Not a scratch on you. Juniper out.',
      'Filed. The clock never stood a chance.',
      'Done with time to spare. I may frame this one.',
    ],
    LineRung.standDown: [
      'Standing down. No harm done, Agent. Juniper out.',
      'Op closed. We will get the next one.',
      'Understood. Desk is clear, Agent.',
    ],
  }),
);

/// The second spy: bright, quick, London, early 30s, the agent's biggest
/// fan. A real choice beside Juniper without another genre.
const hale = Handler(
  id: 'hale',
  name: 'Hale',
  pack: 'spy',
  packName: 'Spy',
  address: 'Agent',
  tagline: 'Bright, quick, London through and through. Your biggest fan.',
  callLabel: 'Field line',
  color: Color(0xFF3D6FA8),
  voice: HandlerVoice(rate: 0.56, pitch: 1.08),
  lines: HandlerLines({
    LineRung.checkIn: [
      'Hale here! {codename} is go. When are we doing it, Agent?',
      'Agent! Big fan, as ever. When can {codename} happen?',
      'Right, {codename}. Give me a time and I will cheer at it.',
    ],
    LineRung.slot: [
      'It is your slot, Agent! {objective}. Off you go.',
      'Showtime for {codename}. I believe in you loudly.',
      'Slot time, Agent. This is the bit where you win.',
    ],
    LineRung.nudge: [
      'Agent, the clock is sprinting. {codename} by {time}.',
      'Tiny update: the clock cheats. {time} is the line.',
      'Still with me? {objective} by {time}.',
      'Agent. {time}. Go.',
      'Now, Agent. You have got this.',
    ],
    LineRung.finalCall: [
      'Hale calling! {codename}. Pick up!',
      'Agent! Final call.',
      'Hale. Now. Pick up.',
    ],
    LineRung.callBack: [
      'Line dropped. Happens to the best of us. {codename} is still open.',
      'Hale again! Not done yet.',
      'Back on, Agent. {codename}.',
    ],
    LineRung.debrief: [
      'Agent! That was brilliant. Telling everyone.',
      'Done! The clock is filing a complaint.',
      'Legend behaviour, Agent. Mission filed.',
    ],
    LineRung.standDown: [
      'Standing down, Agent. Still your biggest fan.',
      'No stress. We go again next time.',
      'Op closed. Proud of you for calling it.',
    ],
  }),
);

/// The ship's mind of the Patient Lantern. Makes up ship's logs for fun,
/// never a number anyone could act on.
const orla = Handler(
  id: 'ship',
  name: 'ORLA',
  pack: 'ship',
  packName: 'Ship AI',
  address: 'Captain',
  tagline:
      'The kindly, slightly too literal mind of the survey ship Patient '
      'Lantern.',
  callLabel: 'Ship comms',
  color: Color(0xFF5B4C9E),
  voice: HandlerVoice(rate: 0.47, pitch: 1.15),
  lines: HandlerLines({
    LineRung.checkIn: [
      'ORLA here. Mission {codename} is logged. When shall I schedule it, '
          'Captain?',
      'Good day, Captain. {codename} is on the manifest. When are we doing it?',
      'Ship log entry: {codename}. Captain, pick a time and I will note it.',
    ],
    LineRung.slot: [
      'Scheduled slot reached. {objective}. Shall we begin, Captain?',
      'Captain, this is the time you chose. {codename} begins.',
      'Slot reached. The ship is ready when you are.',
    ],
    LineRung.nudge: [
      'Amber alert. {codename} still pending. Last safe moment {time}.',
      'Captain, the ship clock and I disagree with your plans. {time}.',
      'Amber, flashing. {objective}. I believe in you, Captain.',
      '{codename}. {time}, Captain.',
      'Now, Captain.',
    ],
    LineRung.finalCall: [
      'All hands. ORLA calling about {codename}.',
      'Captain. {codename}. Now.',
      'ORLA here. Pick up, Captain.',
    ],
    LineRung.callBack: [
      'Comms dropped, mission still open. Re-establishing contact.',
      'ORLA again, Captain. We were mid sentence.',
      'Channel restored. {codename} is still open.',
    ],
    LineRung.debrief: [
      'Mission logged as a triumph. The ship is proud of you.',
      'Ship log: the Captain did it. Underlined twice.',
      'Logged. I have added a small celebratory chime.',
    ],
    LineRung.standDown: [
      'Mission archived. No penalties aboard this ship.',
      'Standing down, Captain. The ship remains entirely on your side.',
      'Archived. We sail on.',
    ],
  }),
);

/// The manager of Lowfield Rovers, a made up club. Calmer, not louder, as
/// the clock runs down.
const gafferMoss = Handler(
  id: 'gaffer',
  name: 'Gaffer Moss',
  pack: 'gaffer',
  packName: 'Football manager',
  address: 'superstar',
  tagline: 'Gravel voiced boss of Lowfield Rovers. You are the star player.',
  callLabel: 'Touchline',
  color: Color(0xFFB4462F),
  voice: HandlerVoice(rate: 0.52, pitch: 0.8),
  lines: HandlerLines({
    LineRung.checkIn: [
      'Gaffer here. Big match today: {codename}. When are you kicking off?',
      'Team sheet says {codename}, superstar. What time is kick off?',
      'Morning, superstar. {codename} is on. Pick your kick off.',
    ],
    LineRung.slot: [
      'Kick off, superstar! {objective}. Out you go.',
      'Your time. {codename}. Enjoy it out there.',
      'Whistle has gone, superstar. {objective}.',
    ],
    LineRung.nudge: [
      'Quiet word, superstar. {codename} by {time}.',
      'Arm round the shoulder. The clock is the opposition, not you. {time}.',
      'Half time. Plenty left in you. {objective} by {time}.',
      '{objective}. {time}.',
      'Now, superstar.',
    ],
    LineRung.finalCall: [
      'Gaffer here, calm as you like. {codename}.',
      'One instruction, superstar. {codename}. Now.',
      'Gaffer. Pick up.',
    ],
    LineRung.callBack: [
      'You walked off the pitch and {codename} is not won yet. Ringing back.',
      'Gaffer again. Back on, superstar.',
      'Still a game on. {codename}.',
    ],
    LineRung.debrief: [
      'What a performance. Player of the match, no question.',
      'Final whistle, and we won. Brilliant, superstar.',
      'That one goes in the club history.',
    ],
    LineRung.standDown: [
      'Subbed off, no drama. Plenty more games, superstar.',
      'Called off. We go again.',
      'Fine by me. Rest up, superstar.',
    ],
  }),
);

/// A rambling hedge wizard who turns errands into quests.
const oldBramble = Handler(
  id: 'quest',
  name: 'Old Bramble',
  pack: 'quest',
  packName: 'Fantasy quest',
  address: 'wayfarer',
  tagline: 'A rambling hedge wizard who turns errands into quests.',
  callLabel: 'Speaking stone',
  color: Color(0xFF6B5B2E),
  voice: HandlerVoice(rate: 0.45, pitch: 0.95),
  lines: HandlerLines({
    LineRung.checkIn: [
      'Old Bramble here. The quest of {codename} awaits. When will you set '
          'out, wayfarer?',
      'A raven at your window, wayfarer. When does {codename} begin?',
      'The map is drawn for {codename}. Name the hour you set out.',
    ],
    LineRung.slot: [
      'The hour you chose has come. {objective}. Off you go!',
      'Boots on, wayfarer. {codename} begins.',
      'Your hour. The road is waiting.',
    ],
    LineRung.nudge: [
      'The sprites are stirring. {codename} by {time}, brave one.',
      'The road grows short. {objective} by {time}.',
      'The candle burns, wayfarer. {time}.',
      '{objective}. {time}.',
      'Go now, wayfarer.',
    ],
    LineRung.finalCall: [
      'The speaking stone glows. {codename}.',
      'Bramble. The bridge is closing. Now.',
      'Wayfarer. Pick up.',
    ],
    LineRung.callBack: [
      'The spell broke and the quest is unfinished. Bramble calls again.',
      'Bramble again, wayfarer. The road still waits.',
      'The stone glows once more. {codename}.',
    ],
    LineRung.debrief: [
      'Sing it in the taverns. The quest is done!',
      'A fine tale for the fireside, wayfarer.',
      'The sprites concede. Well walked.',
    ],
    LineRung.standDown: [
      'Rest now, wayfarer. Even heroes lay down their packs.',
      'The quest can wait for another moon.',
      'Lay down your pack. No shame in it.',
    ],
  }),
);
