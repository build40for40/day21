import type { MissionFixture } from "../lib/types";

/** Briefed Monday evening, due before a seven o'clock drive on Tuesday. */
export const fuel: MissionFixture = {
  title: "COPPER KETTLE",
  goal: "Fill the car's tank before leaving for Manchester",
  stakes: "Running dry on the way and needing to be rescued, again.",
  intel: "Pay at pump is the quick way in. Go tonight, not on the way: the morning never has the ten minutes it promises. Intel is general.",
  briefedAt: "2026-11-30T18:10",
  deadline: "2026-12-01T07:00",
  checkIns: [
    { at: "2026-11-30T19:00", purpose: "Home from work with shoes still on: the easiest moment to go. Ask if they're going now." },
    { at: "2026-11-30T21:00", purpose: "Should be done by now. If not, this is the last sensible time tonight." },
    { at: "2026-12-01T06:15", purpose: "Morning fallback: if the tank isn't full they need to leave fifteen minutes early." },
  ],
};

/** A slip that has to be in a book bag before the school run. */
export const slip: MissionFixture = {
  title: "PAPER LANTERN",
  goal: "Sign the school trip permission slip and put it in the book bag",
  stakes: "She misses the school trip.",
  intel: "Sign it and put it straight in the bag in one move: a signed slip on a table is a slip that stays home.",
  briefedAt: "2026-11-30T19:30",
  deadline: "2026-12-01T08:15",
  checkIns: [
    { at: "2026-11-30T20:15", purpose: "At home with the slip on the fridge. Ask them to sign it and bag it now." },
    { at: "2026-12-01T07:40", purpose: "Before the school run. Confirm the slip is in the bag." },
  ],
};
