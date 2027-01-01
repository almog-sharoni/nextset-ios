# Decisions: Progress, History, Body weight, Backup, Settings, Reminders

### Save works at once on the weigh-in and waist sheet

- Question: Should Save wait for a touch when the number is the one of last time?
- Choice: No. With an earlier value Save works at once and names what it stores ("Save 81.5 kg"); without one it waits and says "Save"; changing a stored entry says "Save". This replaces D-414 and D-438.
- Why: The same weight as last time is a common answer, and a grey button looked broken. The name on the button shows what is stored; there is no Undo to promise.

### What is compared with what

- Question: How can a hard and an easy day of a plan be kept from reading as a step back?
- Choice: Last time is the session of the same plan day that was not a lighter week. Eight-week words leave out lighter weeks and "not feeling well"; from 4 sessions the better of the first two stands against the better of the last two, with 2 or 3 only sessions of one plan day (or none) are compared. The charts Heaviest and One rep draw one point per seven days.
- Why: A change is only claimed where the two workouts can be compared.

### Where an exercise is not counted

- Question: What does the headline do with an exercise whose 2 or 3 workouts belong to different plan days?
- Choice: It is not counted, as if it had been done once.
- Why: Claiming a change from a light to a heavy day would be invented.

### A lighter week as the newest workout

- Question: What does the row in All exercises say?
- Choice: Only when it was: "Done on Thursday" / "בוצע ביום חמישי".
- Why: Less weight in a lighter week is meant, not a loss.

### Where the line under the big number stands

- Question: Beside the number or under it?
- Choice: Under it.
- Why: Beside it the words would be cut at large text and in long units.

### Which weights get a caption

- Question: Should help also get a caption?
- Choice: No. Only per hand, per leg and plates only, once in a block.
- Why: Where the weight is help the words beside it already say help.

### Sets of a past workout as one button

- Question: What is tapped to change a set?
- Choice: The sets of one exercise are one button that opens the change page at that exercise.
- Why: One large target; the name above still opens the exercise page.

### Choices that keep their size

- Question: What happens to the three result tabs when they do not fit?
- Choice: The titles wrap, and at accessibility sizes the choices stand below each other; no scaling and no size limit.
- Why: Shrunk or cut titles could not be read.

### One weigh-in is not an average

- Question: When is the number called an average?
- Choice: Only when the 7-day window holds more than one weigh-in.
- Why: One measurement is just that measurement.

### Words changed

- Question: which words differ from before?
- Choice: the lists below (Hebrew old -> new, then English sentences that are gone and new ones).
- Why: Hebrew without commands to a man and one word (גיבוי) for a copy of the data; shorter and plainer sentences; units keep their side.

Hebrew changed:

- "%lld already here": "%lld כבר כאן" -> "כבר כאן: %lld"
- "%lld are already here": "%lld כבר נמצאים כאן" -> "כבר כאן: %lld"
- "%lld changed": "%lld השתנו" -> "עודכן: %lld"
- "%lld new": "%lld חדשים" -> "חדש: %lld"
- "%lld removed": "%lld יוסרו" -> "יימחק: %lld"
- "1 new": "אחד חדש" -> "חדש: 1"
- "7-day average": "ממוצע 7 ימים" -> "ממוצע של 7 ימים"
- "7-day average: %@": "ממוצע 7 ימים: %@" -> "ממוצע של 7 ימים: %@"
- "A copy keeps it safe if the phone is lost.": "עותק שומר על הנתונים אם הטלפון הולך לאיבוד." -> "גיבוי שומר על הנתונים אם הטלפון הולך לאיבוד."
- "Choose a copy": "בחירת עותק" -> "בחירת גיבוי"
- "Delete": "מחק" -> "מחיקה"
- "Down %@": "%@ פחות" -> "ירידה של %@"
- "Down %@ a week": "%@ פחות בכל שבוע" -> "ירידה של %@ בשבוע"
- "Down %@ since %@": "%1$@ פחות מאז %2$@" -> "ירידה של %1$@ מאז %2$@"
- "Enter a measurement above zero.": "הזן מדידה גדולה מאפס." -> "המדידה צריכה להיות גדולה מאפס."
- "Enter a weight above zero, or leave the field empty.": "הזן משקל גדול מאפס, או השאר את השדה ריק." -> "המשקל צריך להיות גדול מאפס, או שדה ריק."
- "Enter a weight above zero.": "הזן משקל גדול מאפס." -> "המשקל צריך להיות גדול מאפס."
- "Everything in this copy is already here.": "כל מה שבעותק כבר נמצא כאן." -> "כל מה שבגיבוי כבר נמצא כאן."
- "Finish a workout and your exercises appear here with charts and records.": "אחרי שתסיים אימון, התרגילים שלך יופיעו כאן עם גרפים ושיאים." -> "אחרי האימון הראשון יופיעו כאן התרגילים, עם גרפים ושיאים."
- "From": "מ-" -> "מינימום"
- "No copy yet": "עוד אין עותק" -> "עוד אין גיבוי"
- "Not exact (clothes, other scale)": "לא מדויק (עם בגדים, משקל אחר)" -> "לא מדויק (עם בגדים או במאזניים אחרים)"
- "Off": "כבוי" -> "כבויות"
- "On": "פועל" -> "פועלות"
- "Pause": "השהה" -> "השהיה"
- "Play": "הפעל" -> "הפעלה"
- "Restore this copy?": "לשחזר מהעותק הזה?" -> "לשחזר מהגיבוי הזה?"
- "Save a copy of the data": "שמירת עותק של הנתונים" -> "שמירת גיבוי של הנתונים"
- "Save a copy to Files": "שמירת עותק בקבצים" -> "שמירת גיבוי ב״קבצים״"
- "See where it is going.": "לראות לאן זה הולך." -> "כמה שקילות, ורואים את הכיוון."
- "Send the copy": "שליחת העותק" -> "שליחת הגיבוי"
- "Started at": "התחלתי ב-" -> "נקודת התחלה"
- "Swipe up or down to turn the figure.": "החלק למעלה או למטה כדי לסובב את הדמות." -> "החלקה למעלה או למטה מסובבת את הדמות."
- "This copy is damaged and can't be used.": "העותק פגום ואי אפשר להשתמש בו." -> "הגיבוי פגום ואי אפשר להשתמש בו."
- "This copy is from a newer NextSet. Update the app first.": "העותק מגרסה חדשה יותר. קודם צריך לעדכן את האפליקציה." -> "הגיבוי מגרסה חדשה יותר. קודם צריך לעדכן את האפליקציה."
- "This is not a NextSet copy.": "זה לא עותק של NextSet." -> "זה לא גיבוי של NextSet."
- "Time for a new copy": "הגיע הזמן לעותק חדש" -> "הגיע הזמן לגיבוי חדש"
- "To": "עד" -> "מקסימום"
- "Up %@": "%@ יותר" -> "עלייה של %@"
- "Up %@ a week": "%@ יותר בכל שבוע" -> "עלייה של %@ בשבוע"
- "Up %@ since %@": "%1$@ יותר מאז %2$@" -> "עלייה של %1$@ מאז %2$@"
- "Week starts on": "השבוע מתחיל ב" -> "תחילת השבוע"
- "Weights in": "משקלים ב" -> "יחידת משקל"
- "Workouts you finish appear here.": "אימונים שתסיים יופיעו כאן." -> "אימונים שהסתיימו יופיעו כאן."
- "Your last copy is %lld days old": "העותק האחרון מלפני %lld ימים" -> "הגיבוי האחרון מלפני %lld ימים"
- "Your last copy is %lld weeks old": "העותק האחרון מלפני %lld שבועות" -> "הגיבוי האחרון מלפני %lld שבועות"
- "Your last copy is 2 weeks old": "העותק האחרון מלפני שבועיים" -> "הגיבוי האחרון מלפני שבועיים"
- "Your last copy is from today": "העותק האחרון מהיום" -> "הגיבוי האחרון מהיום"
- "Your last copy is from yesterday": "העותק האחרון מאתמול" -> "הגיבוי האחרון מאתמול"
- "on track": "בקצב" -> "בקצב הנכון"

Removed:

- "No exercise was done twice in 8 weeks." ("אף תרגיל לא בוצע פעמיים ב-8 שבועות.")
- "%@. You need %@." ("%1$@. צריך %2$@.")
- "%lld reps fewer" ("%lld חזרות פחות")
- "%lld reps more" ("%lld חזרות יותר")
- "About NextSet" ("על NextSet")
- "Best single" ("שיא לחזרה אחת")
- "Everything is on this iPhone only. A copy keeps it safe if the phone is lost." ("הכול נמצא רק ב-iPhone הזה. עותק שומר על הנתונים אם הטלפון הולך לאיבוד.")
- "One rep fewer" ("חזרה אחת פחות")
- "One rep more" ("חזרה אחת יותר")
- "One rep, estimated" ("חזרה אחת, הערכה")
- "Sets in the last 7 days. Stronger colour, more sets." ("סטים ב-7 הימים האחרונים. צבע חזק יותר, יותר סטים.")
- "What is in the file" ("מה יש בקובץ")

New:

- "%@, estimated": "%@, משוער"
- "%@, least help": "%@, הכי מעט עזרה"
- "%@, most in one workout": "%@, הכי הרבה באימון אחד"
- "%@, your best": "%@, השיא שלך"
- "%@. Your goal needs %@.": "%1$@. ליעד צריך %2$@."
- "%lld reps fewer than last time": "%lld חזרות פחות מהפעם הקודמת"
- "%lld reps more than last time": "%lld חזרות יותר מהפעם הקודמת"
- "7-day average.": "ממוצע של 7 ימים."
- "7-day average. %@.": "ממוצע של 7 ימים. %@."
- "Calculated from your sets, not lifted.": "מחושב מהסטים, לא הורם בפועל."
- "Done %@": "בוצע %@"
- "Everything is on this iPhone only. A copy holds your workouts, plans, own exercises and weight.": "הכול נמצא רק ב-iPhone הזה. הגיבוי כולל את האימונים, התוכניות, התרגילים שלך והמשקל."
- "File format": "מבנה הקובץ"
- "For a computer": "למחשב"
- "Less weight, no pause": "פחות משקל, בלי מנוחה"
- "More about this set": "עוד על הסט"
- "No further rep was possible": "לא הייתה אפשרות לעוד חזרה"
- "One rep": "חזרה אחת"
- "One rep fewer than last time": "חזרה אחת פחות מהפעם הקודמת"
- "One rep more than last time": "חזרה אחת יותר מהפעם הקודמת"
- "Opens this workout for changes": "פתיחת האימון לתיקון"
- "Save %@": "שמירת %@"
- "Save a copy of your log": "כדאי לשמור גיבוי של היומן"
- "Save without these sets": "שמירה בלי הסטים האלה"
- "Weight %@": "משקל גוף %@"
- "Weight %@, %@": "משקל גוף %1$@, %2$@"
- "Your sets in the last 7 days": "הסטים שלך ב-7 הימים האחרונים"
- "could do %lld more": "נשאר כוח לעוד %lld"
- "could do %lld or %lld more": "נשאר כוח לעוד %1$lld או %2$lld"
- "could do 1 more": "נשאר כוח לעוד אחת"
- "could do 4+ more": "נשאר כוח לעוד 4+"
- "could do no more": "לא נשאר כוח לעוד"
- "Nothing to compare yet in the last 8 weeks.": "אין עדיין מה להשוות ב-8 השבועות האחרונים."
- "1 done once": "תרגיל אחד בוצע פעם אחת" (before: "%lld done once" with 1, "1 בוצעו פעם אחת"). The list behind the map says "1 set" instead of "1 sets".
