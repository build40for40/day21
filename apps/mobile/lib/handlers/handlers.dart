import 'package:flutter/painting.dart';

import 'handler.dart';

// One handler for now: Mum, head of the spy section. Her character bible
// is docs/mum.md. The pack structure stays, so future packs (coach,
// politics) add handlers here, and the picker comes back once there's
// more than one.
//
// The fast follows are written in workers/api/src/voices.json, waiting to
// be added: Tally (ship AI, "Captain"), Bernie (football gaffer, "Skip")
// and Thistle (fantasy, "Traveller").
//
// Every pool below mirrors that file, which the Worker and the pre-render
// script read. Change a line in both places: a test fails if they differ.
// Her voice id lives there too, not in the app or any prompt.

/// Every handler they can pick.
const handlers = [mum];

Handler handlerById(String? id) =>
    handlers.firstWhere((h) => h.id == id, orElse: () => mum);

/// Mum. Lines get shorter and quieter as the rungs climb, never angrier.
/// The first three debrief lines are the pride lines for finishing early.
const mum = Handler(
  id: 'mum',
  name: 'Mum',
  pack: 'spy',
  packName: 'Spy',
  tagline: 'Head of the section. Dry, unflappable, quietly fond of you.',
  callLabel: 'Secure line',
  color: Color(0xFFC9A55C),
  voice: HandlerVoice(rate: 0.45, pitch: 0.85),
  lines: HandlerLines({
    LineRung.checkIn: [
      'Mum here. Quick one. {objective}. Where are we?',
      'The window\'s still open, but it\'s not getting any wider. Status on {objective}?',
      'I\'ve had tea. You\'ve had time. {objective}, Agent. Done, or not yet?',
      'Time\'s moving, Agent, and the target is getting antsy. {objective}. Done, or not yet?',
      'Agent, Mum here. The file on {codename} is still open on my desk. Done, or not yet?',
      'The guard changes soon, Agent, and that\'s your window. Done, or not yet?',
      'Mum here, checking in on the op. Where are we, Agent? Done, or not yet?',
      'Quiet line, quick question. Have you made your move yet, Agent?',
    ],
    LineRung.slot: [
      'This is the time you picked, Agent. {objective}. Now.',
      'Your window\'s open. {objective}. I\'ll hold the line.',
      'You named this hour, Agent. {objective}. Off you go.',
      'The hour you chose. {codename} is go.',
      'This is your slot, Agent. One step now, the rest later.',
      'The hour you picked has arrived. Quietly, efficiently, now.',
      'Your slot, Agent. In and out. I\'ll be here.',
      'Right on time. Go and do the thing, Agent.',
    ],
    LineRung.nudge: [
      'The window\'s narrowing, Agent, and you won\'t get these hours back. One step on {objective}. Now.',
      'New day, same target. {objective}. You have until {time}.',
      'Put {objective} at the top of the list, Agent. {time} is the line.',
      'Last clean shot before {time}. {objective}.',
      'One step on the op now, Agent. Just the one.',
      'Agent. The clock is not on our side today.',
      '{objective}. {time}.',
      'One step. Now, Agent.',
    ],
    LineRung.finalCall: [
      'Final window, Agent. {stakes}. {objective}. Now.',
      'Agent, I can\'t stress this enough. {stakes}. Do it.',
      'It\'s time. {stakes}. {objective}.',
      '{objective}. Now, Agent.',
      'Agent, it\'s Mum. It\'s time. Do it now.',
      'Agent. Pick up. This is the one.',
      'Now, Agent. Quietly. Do it.',
      'Mum on the line. It\'s time.',
    ],
    LineRung.callBack: [
      'Line dropped, Agent, and {objective} is still open. Back on.',
      'Mum again. We weren\'t finished. {objective}.',
      'The line crackled out. {codename} is still open.',
      'Back on the line, Agent. {objective}. Where are we?',
      'Mum again. We weren\'t quite finished, you and I.',
      'The line crackled. It happens. Pick up, Agent.',
      'Ringing back, Agent. Still with me?',
      'Mum here, back on the line. Let\'s finish this, Agent.',
    ],
    LineRung.debrief: [
      'Early. You did it early. I knew recruiting you was the right call, Agent. You\'re going to do big things.',
      'Do you know how rare that is? Filed before the deadline, clean as a whistle.',
      'Keep this up and they\'ll be writing about you. Well, they won\'t. But I will.',
      'Filed, sealed, and nobody will ever know. Well done, darling.',
      'Mission complete. Quietly brilliant, which is the only kind we do.',
      'Documents received. Verified. That\'s the gold standard, Agent.',
      'Clean work, Agent. The clock never stood a chance.',
      'Done. I shan\'t say I\'m proud. But I am.',
    ],
    LineRung.standDown: [
      'Standing down. No harm done, Agent. Mum out.',
      'Op closed. We regroup and go again.',
      'Understood. Desk\'s clear. Get some rest, Agent.',
      'We lost this one. It happens to the best of us, and you are one of the best.',
      'Disappointing, but not the end. There\'s always a rescue mission.',
      'Noted and filed. Nobody will ever know.',
      'Mum out. The next one\'s ours.',
      'Fine. Tea, then the next job.',
    ],
  }),
  ritual: HandlerRitual(
    open: [
      'Securing line. [[scrambler]] Line is secure.',
      'One moment. Scrambling. [[scrambler]] We are clear.',
      'Securing the line. [[scrambler]] Secure.',
    ],
    closing: '[[click]]',
  ),
);
