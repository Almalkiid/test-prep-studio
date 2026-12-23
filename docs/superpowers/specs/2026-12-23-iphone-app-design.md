# Test Prep Studio for iPhone: design

Status: approved 2026-12-23. Built on the branch `ios-app`; the first draft came before this document.

## Why

The question bank can be practised on the iPhone without a browser or a connection, in the same way as Flashcard Studio and
Study Studio.

## Goals

- Everything the web app does: load a bank, practise sets, score every topic, retest mistakes, estimate the exam score.
- The same answers as the web app from the same questions and history.
- Question files move between the phone and the web app in both directions.
- Two pages on an open folding iPhone.

## Not in this version

- Account sync. The other two iPhone apps are still finishing theirs; this app follows when that code is settled.
- Widget, reminders, read aloud, timed mock exam.
- Opening flashcards for a weak topic (the Obsidian plugin does that).

## Must not happen

- A question whose words differ from the PDF.
- A bank or a history lost or overwritten because a file could not be read.
- Question banks in this repository.

## Approaches

| Way | For | Against |
|---|---|---|
| **Native SwiftUI, rules translated (chosen)** | Works offline, feels like the other two apps, reuses their code | The rules exist twice, so tests must hold them together |
| The web app inside a web view | Little new code | Feels like a web page, and iOS can clear its storage |
| Share the TypeScript rules through JavaScriptCore | One set of rules | A second language at run time, and slower to debug |

Ed chose the way by asking for it to be made like the other two apps.

## How it works

- **Place:** `ios/` in this repository, as in Study Studio.
- **Rules** (`Core`): a translation of `src/core`. `test/ios-parity.test.ts` writes the web app's answers to a file, and the Swift
  tests must give the same ones.
- **PDFs:** PDFKit. Its text of a page can have lines out of order, so lines are sorted by their place on the page.
- **Storage:** a folder for each subject, with its questions and its progress. An unreadable subject is left untouched.
- **Opening a question file** adds to the subject with the same name. It never replaces. An unfinished set comes along, unless one
  is already going on the phone.
- **When a subject cannot be read:** while the phone still keeps it locked, nothing can be added, so the same subject cannot be
  there twice. It is read again when the app comes back.

## Different from the web app on purpose

- **AI questions cannot join a real question bank,** and never count in the estimated exam score. On the web they can, which hides
  the estimate or lowers it. The web app is not changed here.
  A web file that mixes both opens as two subjects, the second named "… (AI)". "CIA Part 2" is kept for the real bank.
- Restoring a backup adds to what is there instead of replacing it.
- Any question of a set is reached from a grid behind "3 of 50", since the strips are too thin to tap.
- A subject can be removed, after a question.

## Known limits

- The HOCK Part 3 mock exam PDFs are a results page in another layout. Neither the web app nor this one reads them.
- Section topics and Settings are one column, also across the fold.
