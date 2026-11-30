import 'package:flutter/painting.dart';

import 'handler.dart';

// The seam for the handler data. The voice and personality branch
// (claude/agent-personality-voice-b7f2c2) brings the full line pools, at
// least 8 lines per rung per handler, and the pre-rendered audio. Swap
// [handlers] for its pack data when it lands; nothing else needs to change.
//
// Spy ships first, with two handlers. Fast follows, in order: Tally (ship
// AI, deadpan, says "Captain"), Bernie (football gaffer, says "Skip") and
// Thistle (fantasy, says "Traveller").

/// Every handler they can pick, spy pack first.
const handlers = [wren, hale];

Handler handlerById(String? id) =>
    handlers.firstWhere((h) => h.id == id, orElse: () => wren);

/// Starter lines only, written to the tone rules. The full pools come from
/// the voice branch.
const wren = Handler(
  id: 'wren',
  name: 'Wren',
  pack: 'spy',
  packName: 'Spy',
  tagline: 'Low, dry and unhurried. Has seen every clock in London lie.',
  callLabel: 'Secure line',
  color: Color(0xFF2F6F5E),
  voice: HandlerVoice(rate: 0.46, pitch: 0.85),
  lines: HandlerLines({
    LineRung.checkIn: [
      'Wren here. {codename} is on the board. When can you fit it in, Agent?',
      'Morning, Agent. {codename} is live. Pick a time and I will hold you to it.',
      'Quiet desk today, so I am watching {codename}. When are you on it?',
    ],
    LineRung.slot: [
      'This is the slot you picked, Agent. {objective}.',
      'Your time, Agent. {codename} starts now.',
      'Slot time. I have the kettle on, you have {objective}.',
    ],
    LineRung.nudge: [
      'The clock is getting ideas, Agent. {codename} by {time}.',
      'Still on {codename}? The clock thinks it is winning.',
      '{time} is the line, Agent. The clock does not negotiate. I have tried.',
      'Agent. {objective}. {time}.',
      'Clock is ahead. Go now, Agent.',
    ],
    LineRung.finalCall: [
      'Wren on the line. {codename}. Pick up, Agent.',
      'Agent. Final call on {codename}.',
      'Wren. Now, Agent.',
    ],
    LineRung.callBack: [
      'Line dropped and {codename} is still open. Ringing back, Agent.',
      'Wren again. We were not finished, you and I.',
      'Back on the line, Agent. {codename}.',
    ],
    LineRung.debrief: [
      'Clean work, Agent. The clock never stood a chance.',
      'Filed. I may frame this one.',
      'Done, and with time to spare. Lovely.',
    ],
    LineRung.standDown: [
      'Standing down. No harm done, Agent. Wren out.',
      'Op closed. We will get the next one.',
      'Understood. Desk is clear, Agent.',
    ],
  }),
);

const hale = Handler(
  id: 'hale',
  name: 'Hale',
  pack: 'spy',
  packName: 'Spy',
  tagline: 'Bright, quick, London through and through. Your biggest fan.',
  callLabel: 'Field line',
  color: Color(0xFF3D5A99),
  voice: HandlerVoice(rate: 0.56, pitch: 1.1),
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
      'Hale calling! {codename}, Agent. Pick up!',
      'Agent! Final call on {codename}.',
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
