import 'package:flutter/painting.dart';

import 'handler.dart';

// Spy ships first, with two handlers. Fast follows, in order: Tally (ship
// AI, deadpan, says "Captain"), Bernie (football gaffer, says "Skip") and
// Thistle (fantasy, says "Traveller"). Their lines and voices are written
// in workers/api/src/voices.json, waiting to be added here.
//
// Every pool below mirrors that file, which the Worker and the pre-render
// script read. Change a line in both places: a test fails if they differ.

/// Every handler they can pick, spy pack first.
const handlers = [wren, hale];

Handler handlerById(String? id) =>
    handlers.firstWhere((h) => h.id == id, orElse: () => wren);

/// Nudges run from chatty to short. Lines without a placeholder are the
/// ones that can be rendered to audio ahead of time.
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
      'Wren here. Operation {codename} is live. When can you slot it in?',
      'Agent. New file on my desk: {codename}. Give me a time and I\'ll hold you to it nicely.',
      'Wren. Nothing\'s on fire. I\'d just like {codename} in the diary before the day gets ideas.',
      'Quiet morning on the Night Desk. One open op. When are you moving on it, Agent?',
      'Agent, I\'ve read the whole dossier. It\'s one page. Name your hour.',
      'Status check. You\'re fine, the op\'s fine, the clock\'s the only one misbehaving. Pick a slot?',
      'The job: {objective}. No disguise needed. When suits, Agent?',
      'Wren. Kettle\'s on, file\'s open. All this op needs is a time. What\'ll it be?',
    ],
    LineRung.slot: [
      'Slot time, Agent. {objective}. Moving now?',
      'That\'s your slot, Agent. {codename} is a go. Copy?',
      'The time you picked has arrived. Punctual of it. On your feet, Agent.',
      'Wren. Your window just opened. Step through it.',
      'Agent, this is the slot you chose. I wrote it down and everything.',
      'It\'s time. {objective}. Tell me when you\'re moving.',
      'Slot\'s here. Nothing fancy required. First step, then the next.',
      'Clock says now, Agent. I\'d trust it on this one. Off you go.',
    ],
    LineRung.nudge: [
      'Something shinier turned up, didn\'t it? It\'ll keep. {codename} won\'t.',
      'Agent, the slot\'s come and gone. No drama. The window\'s still open, just narrower.',
      'Window is narrowing on {codename}. Last safe moment is {time}.',
      'Wren. The clock and I had a word. It refuses to slow down. Shall we get ahead of it?',
      'Agent. {codename} is still open. {time} is the line. Copy?',
      'Whatever you\'re doing will be there afterwards. One small first step, Agent.',
      '{objective}. Still yours. Still doable.',
      'Agent. Now\'s good.',
    ],
    LineRung.finalCall: [
      'Final mission call. {codename}. Pick up, Agent.',
      'Wren calling. This is the final window. Pick up and I\'ll stay on the line.',
      'Agent. It\'s time. Pick up.',
      'Secure line for you, Agent. {codename}, last safe moment {time}.',
      'This is the call. One job, and you\'ve got company. Answer when ready, which is now.',
      'Wren. {objective}. I\'m on the line until it\'s done.',
      'Agent, this is the bit where I ring you. Pick up.',
      'Final window. Shoes on, pick up, talk to me.',
    ],
    LineRung.callBack: [
      'Line dropped and {codename} is still open. Calling you back.',
      'We got cut off, Agent. No matter. Ringing you back.',
      'Wren again. The line went quiet and the op\'s still open. Pick up.',
      'Lost you for a moment there. I\'m back on the line when you are.',
      'Agent, the call ended before the op did. Easily fixed. Calling.',
      '{codename} isn\'t closed yet, so neither is this line. Ringing back.',
      'Dropped line. It happens in this trade. Picking it back up.',
      'Still here, Agent. Still calm. Calling you back now.',
    ],
    LineRung.debrief: [
      'Clean op. Not a scratch on you. Wren out.',
      'Operation closed. Tidy work, Agent. I\'m putting the kettle on.',
      'Done. I\'m stamping the file, and the stamp has never sounded better.',
      'Mission complete. The clock lost, you won. Wren out.',
      'File closed. I\'d say I never doubted you, and for once it\'s true.',
      'That\'s the op wrapped. You made it look easy, and I know it wasn\'t. Well done, Agent.',
      'Copy that. Filed under handled, in my best handwriting.',
      'All done. The Night Desk is very nearly cheerful. Go and enjoy your day.',
    ],
    LineRung.standDown: [
      'Standing down. No harm done, Agent. Wren out.',
      'Stood down. No report to file, no questions asked. I\'m here when the next one comes in.',
      'Copy that. The file goes back in the drawer, and the drawer doesn\'t judge.',
      'Understood. Op stood down. Knowing when to stop is part of the job.',
      'Stand down confirmed. Nothing to explain, nothing to make up for.',
      'Stood down, with my blessing. Today had other plans. That\'s allowed.',
      'File closed gently. No marks on your record, because there isn\'t a record.',
      'Standing down. You made a decision, which is what agents are for. Speak soon.',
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
      'Agent! Hale on comms. Operation {codename} just landed on my desk and honestly it looks doable. When are we doing it?',
      'Me again. I\'ve got the file, a biscuit and a good feeling. Pick a time and I\'ll watch the clock for you.',
      'Hale here. I\'ve highlighted the important bit of {codename}. It\'s all one bit. When suits you?',
      'Hi! I\'ve drawn today\'s op on the whiteboard. It\'s a very short drawing. What time shall I put next to it?',
      'The job: {objective}. I\'ve read it twice, mostly out of excitement. When do you fancy it?',
      'Good news. Today\'s operation needs exactly one brilliant Agent. That\'s you. What time works?',
      'It\'s Hale! My chair\'s wobbly, my pen works and the op is ready when you are. When are you?',
      'Quick check-in, Agent. Want to pick a slot now so future us can relax?',
    ],
    LineRung.slot: [
      'Agent! It\'s the slot we picked. {objective}. I\'ll count you in.',
      'It\'s time! I\'ve been watching the clock so you didn\'t have to. Off we go.',
      'Hale here. Slot\'s arrived, right on schedule. Ready when you are, and you\'re ready.',
      'This is the one we said. {codename} is a go. Go on!',
      'Agent, that\'s our slot. I\'ve got my good pen out. First step?',
      'Okay, it\'s now! No rush, but also now. You\'ve got this.',
      'Slot time. One small step and I\'ll tick the first box.',
      'The clock says it\'s our turn, Agent. {objective}.',
    ],
    LineRung.nudge: [
      'So the slot we picked has sort of wandered off. Not a problem. New slot?',
      'I think something interesting ambushed you. Happens to me with biscuits. {codename} first?',
      'Small update from the desk. The clock is doing that thing where it keeps going.',
      'No panic at all. I\'ve just moved {codename} to the top of the whiteboard and underlined it.',
      'Agent, I\'m not worried. I\'m just looking at the clock quite a lot. Last safe moment is {time}.',
      'Whatever you\'re doing will keep. {objective} first, then straight back to it.',
      'One small step, Agent. I\'ll count you in.',
      'Agent. Now\'s great.',
    ],
    LineRung.finalCall: [
      'Okay, this is me actually calling. {codename}. Pick up, Agent!',
      'Agent, it\'s Hale. We\'re in the final window. Pick up and I\'ll count you in.',
      'It\'s time. I\'m calling, and I\'m not hanging up until it\'s done.',
      'Hale calling about {codename}. Last safe moment is {time}. Pick up?',
      'This is the call! Calm voice, I promise. Pick up.',
      'Agent. Just the one thing now. {objective}. Answer and we\'ll do it together.',
      'Final window, Agent. I\'ve put my biscuit down. Pick up.',
      'Hale on the line. Shoes on, pick up, talk to me.',
    ],
    LineRung.callBack: [
      'We got cut off! Not a problem. {codename} is still open, so I\'m ringing back.',
      'Hale again. The line dropped, I didn\'t. Calling you back.',
      'Lost you for a second. Totally fine. Ringing back now.',
      'Agent, the call ended a bit early. Easy fix. Pick up?',
      'Me again! The op\'s still open and I\'m still here. Calling.',
      'Line went quiet. I talked to the biscuit for a bit. Ringing you back.',
      'Still on it, Agent. Still calm. Calling you back.',
      '{codename} isn\'t done yet and neither am I. Ringing back.',
    ],
    LineRung.debrief: [
      'Done! I never doubted you. I doubted the clock a bit. Brilliant work, Agent.',
      'Mission complete! I\'m doing a small lap of the office. The chair came with me.',
      'You did it! I\'m writing done on the whiteboard in the green pen. The good green pen.',
      'That\'s it, Agent, operation closed. I\'d like it noted that I was calm the entire time.',
      'Yes! Finished. I\'m having the celebration biscuit. I\'ve been saving it.',
      'Done and done. Honestly, watching you work is the best part of this job.',
      'Operation complete. I\'m filing it under handled, which is my favourite drawer.',
      'That\'s a wrap, Agent. The clock never stood a chance. Go and enjoy your day.',
    ],
    LineRung.standDown: [
      'Standing down, copy that. Honestly a good call. The file goes back in the drawer and nobody\'s cross.',
      'Stood down! No problem at all. I\'ve rubbed it off the whiteboard and the whiteboard looks relieved.',
      'Copy, Agent. Operation stood down. That\'s a decision, and deciding is the job. Nice one.',
      'Understood. It\'s off the list, no paperwork, no fuss. I\'ll be here for the next one.',
      'Standing down. Totally fine. Some days the best move is not today, and you spotted it.',
      'Got it. File closed, biscuit still mine, everybody\'s fine. Talk soon, Agent.',
      'Stand down confirmed. Nothing to feel bad about, and I\'d know, I read the whole file.',
      'Okay! Stood down. I think that was the smart play, and I\'m not just saying that.',
    ],
  }),
);
