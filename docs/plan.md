# Test Prep Studio: plan

Approved 3 December 2026. Version 1 is built and being tested.

## What it does

You load a question bank. It tests you 10 questions at a time, scores every topic, and gives you the next 10 until the
bank is finished. The score updates after every set.

There are two ways to load questions:

1. **Upload a test bank** (PDF, Excel or CSV). The questions are used exactly as written.
2. **Upload a book.** AI writes the questions and shows the page each one came from.

## What others do, and how we do better

Five projects were read for ideas. No code is copied or forked.

| Project | How it picks questions | How it scores | What we do better |
|---|---|---|---|
| exameow | In order, or unanswered first at random | One overall score; keeps only your last answer | Choose by topic, and score every topic |
| CloudCertPrep | Reserves 20% of a set for new questions, the rest can repeat | By section, AWS exams only | Finish the bank before repeating, for any exam |
| Examplar | Weak questions that are due first | Repeats count towards accuracy | Repeats never raise your score |
| TeXDeck | AI writes papers that lean towards weak topics | By topic, newest answers count most | Use your real question bank as well |
| AMC Study OS | Past mistakes and unsure answers first | By topic, for one medical exam | Any exam |

**Our biggest advantage is reading PDF test banks directly.** exameow imports banks from Excel or CSV, and Examplar from
its own file format. A test on a real bank of 16 PDFs found all 1,370 questions, each with four options, a marked answer,
a topic and an explanation, without using AI.

## How it chooses the next 10

1. Only questions you have never seen, until the bank is finished.
2. Sections are mixed in the same proportions as the real exam.
3. Topics you have answered least come first, with no more than 2 questions from one topic.
4. Once every topic has been tried, your weakest topics come first.
5. When a section runs out, the other sections fill the set.

**Retest my mistakes** is a separate button. It brings back questions you got wrong or marked Unsure. A question leaves
the list after you answer it correctly and mark it Sure on two different days.

## How it scores

- **Only your first answer to a question counts.** Seeing it again cannot raise your score.
- **Every score shows how many questions are behind it,** such as "82% of 40".
- **A topic with too few answers says "Not enough yet"** instead of showing a misleading number.
- **A section is "Ready" only when it is clearly above your target,** not just on it. The target starts at 80% and can be
  changed.
- **A correct but Unsure answer** counts as correct, and is also added to the retest list.
- **AI questions have their own score,** separate from the real bank.

It does not predict your official exam score.

## How it looks

Clean and premium, in the same style as Flashcard Studio: white cards on a soft grey page, one blue, rounded corners and
large text. Each screen has one main button. The mock-up covers home, question, results and topic scores.

## Version 1

Each step is finished only when its test passes.

| Step | What gets built | Finished when |
|---|---|---|
| 1 | Read a PDF test bank in the browser | All 1,370 questions load, and 30 random ones match the PDF word for word |
| 2 | Sets of 10 with Sure/Unsure | A simulated user finishes the whole bank with no question repeated |
| 3 | Results: mistakes explained, score by topic and section | The scores match a hand calculation |
| 4 | Retest my mistakes, bank progress bar, daily target and streak | Three days of use give the right list and streak |
| 5 | Phone layout, backup file, put it online | Three sets completed on a phone, and progress restored on another device |

**Main risk:** the PDF test used a desktop tool. The browser reads PDFs differently, so step 1 comes first.

## Later

1. Excel and CSV banks
2. Upload a book and let AI write the questions, with the estimated cost shown first
3. Timed mock exam
4. Send mistakes to Flashcard Studio
5. Same progress on every device automatically, and reminders (both need a server)

## How it is built

**Chosen: a web app that runs entirely in the browser.** It is written in TypeScript. Questions and progress stay on your
device, there is no account and no running cost, and it works on a phone, Mac or work laptop.

Other ways considered:

- **A web app with a server:** progress would sync automatically, but it costs money and stores other people's questions.
- **An Obsidian plugin:** it could reuse more of Flashcard Studio, but only Obsidian users could use it.

## Rules

- No question banks or books are ever stored in this repository. They belong to their publishers.
- No code from the projects above.
