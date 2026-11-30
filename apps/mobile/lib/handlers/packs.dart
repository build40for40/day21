import 'package:flutter/painting.dart';

import 'handler_pack.dart';

/// The four genre packs. All original: no films, books, games or real clubs.
const handlerPacks = [spyPack, shipPack, gafferPack, questPack];

HandlerPack packById(String? id) =>
    handlerPacks.firstWhere((pack) => pack.id == id, orElse: () => spyPack);

const spyPack = HandlerPack(
  id: 'spy',
  name: 'Juniper',
  genre: 'Spy',
  tagline:
      'Dry, unflappable, has run a hundred agents from a room with no windows.',
  agentName: 'agent',
  callLabel: 'Secure line',
  color: Color(0xFF2F6F5E),
  voice: HandlerVoice(rate: 0.5, pitch: 0.9),
  lines: HandlerLines(
    checkIn:
        'Juniper here. Operation {codename} is live. When can you slot it in?',
    slot: 'Slot time, agent. {objective}. Moving now?',
    nudges: [
      'Window is narrowing on {codename}. Last safe moment is {time}.',
      'Agent. {codename} is still open. {time} is the line. Copy?',
      'This is not a drill. {objective}. Go now.',
    ],
    finalCall: 'Final mission call. {codename}. Pick up, agent.',
    callBack: 'Line dropped and {codename} is still open. Calling you back.',
    debrief: 'Clean op. Not a scratch on you. Juniper out.',
    standDown: 'Standing down. No harm done, agent. Juniper out.',
  ),
);

const shipPack = HandlerPack(
  id: 'ship',
  name: 'ORLA',
  genre: 'Ship AI',
  tagline: 'The kindly, slightly too literal mind of the survey ship Patient Lantern.',
  agentName: 'crew member',
  callLabel: 'Ship comms',
  color: Color(0xFF3D5A99),
  voice: HandlerVoice(rate: 0.47, pitch: 1.15),
  lines: HandlerLines(
    checkIn: 'ORLA here. Mission {codename} is logged. When shall I schedule it, crew member?',
    slot: 'Scheduled slot reached. {objective}. Shall we begin?',
    nudges: [
      'Amber alert. {codename} still pending. Last safe moment {time}.',
      'Amber alert, flashing. {objective}. I believe in you, crew member.',
      'Red lights on deck. {codename} needs you now.',
    ],
    finalCall: 'Red alert, all hands. ORLA calling about {codename}.',
    callBack: 'Comms dropped, mission still open. Re-establishing contact.',
    debrief: 'Mission logged as a triumph. The ship is proud of you.',
    standDown: 'Mission archived. No penalties aboard this ship.',
  ),
);

const gafferPack = HandlerPack(
  id: 'gaffer',
  name: 'Gaffer Moss',
  genre: 'Football manager',
  tagline: 'Gravel voiced boss of Lowfield Rovers. You are the star player.',
  agentName: 'superstar',
  callLabel: 'Touchline',
  color: Color(0xFFB4462F),
  voice: HandlerVoice(rate: 0.55, pitch: 0.8),
  lines: HandlerLines(
    checkIn:
        'Gaffer here. Big match today: {codename}. When are you kicking off?',
    slot: 'Kick off, superstar! {objective}. Get out there.',
    nudges: [
      'We are drawing at half time. {codename}, kick off by {time}.',
      'Come on! The clock is running on {codename}. {time} is the whistle.',
      'Injury time looming. {objective}. Now, superstar!',
    ],
    finalCall: 'Cup final, injury time. Gaffer on the line about {codename}.',
    callBack:
        'You walked off the pitch and {codename} is not won yet. Ringing back.',
    debrief: 'What a performance. Player of the match, no question.',
    standDown: 'Subbed off, no drama. Plenty more games, superstar.',
  ),
);

const questPack = HandlerPack(
  id: 'quest',
  name: 'Old Bramble',
  genre: 'Fantasy quest',
  tagline: 'A rambling hedge wizard who turns errands into quests.',
  agentName: 'wayfarer',
  callLabel: 'Speaking stone',
  color: Color(0xFF6B5B2E),
  voice: HandlerVoice(rate: 0.45, pitch: 0.95),
  lines: HandlerLines(
    checkIn: 'Old Bramble here. The quest of {codename} awaits. When will you set out, wayfarer?',
    slot: 'The hour you chose has come. {objective}. Off you go!',
    nudges: [
      'The sprites are stirring. {codename} by {time}, brave one.',
      'The road grows short. {objective}. The sprites are winning.',
      'The bridge is closing, wayfarer. Go now.',
    ],
    finalCall: 'The speaking stone glows. Old Bramble calls about {codename}.',
    callBack:
        'The spell broke and the quest is unfinished. Bramble calls again.',
    debrief: 'Sing it in the taverns. The quest is done!',
    standDown: 'Rest now, wayfarer. Even heroes lay down their packs.',
  ),
);
