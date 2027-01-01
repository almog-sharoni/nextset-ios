# w3-screen: the screen of the workout (packet 2)

- **D-650** The page is drawn from a snapshot (`WorkoutPicture`) that `WorkoutPageView` exchanges itself, not from the
  model: at the hit of the print, at the landing of a mark, at the end of a rest. The store is always ahead of the picture,
  never behind it, so nothing on the page changes before its motion. The question is drawn and touched by two layers: what is
  seen may still fade, what a finger and VoiceOver find exists only while it asks.
- **D-651** All places come from one `PrintGeometry`, page and block alike; `WorkoutPlaces` adds only what the page alone
  needs. What belongs under the block (person, name, question, weight) is drawn below `PrintBlock`, what stands on it
  (summary, window of the rest, hints) above. The Undo message of the app stands above the block, never on it.
- **D-652** Words are measured before they are set (`WordFit`): one size that fits its room, never cut in the middle of a
  word and never shrunk by the system. They grow up to 1.33 times (`WordScale`); digits do not grow.
- **D-653** A finger anywhere on the screen is seen by one recognizer over the whole page that never recognises anything
  (`FingerWatcher`), so the end of the rest waits for every finger (contract 4.8) without each button knowing of it.
- **D-654** "Always for both" stands only where both exercises really get the time: in a superset. While two exercises take
  turns the choice is kept for the exercise it is made on, and its name says so.
- **D-655** "Each hand", "help" and "on each side" stand on the base line of the weight, with the unit raised above, when
  they do not fit beside the marks.
- **D-656** With display zoom (320 points wide) the screen is laid out for 375 and made smaller as a whole, drawing and
  fingers alike.
- **D-657** What closes by itself (window of the rest, minus and plus of the weight) stays longer in a UI test and with
  VoiceOver: a simulator needs seconds to find a button.
- **D-658** The mini bar says what the next tap is about: "Rest 1:12" or "Set 2 is waiting" above the name of the workout;
  before the first set the name above "0 of 17 sets". It also says so long after the rest, when its timer is gone.
- **D-659** UI tests can open any day of the plan with any number of sets done (`-uiTestingDay`, `-uiTestingSetsDone`): the
  sets go through the same `logSet` as a tap, so the pictures of the last set need no seventeen taps.
