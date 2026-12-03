# Version 1 build plan

Builds [plan.md](plan.md). A TypeScript web app that runs in the browser: Vite, Preact, pdfjs-dist, idb-keyval, Vitest.

## Decisions

- **Sections:** HOCK PDFs do not name the section. It comes from the study unit: CIA Part 2 units 1-7 are A, 8-15 are B,
  16-17 are C, with exam weights 50/40/10. Any other HOCK bank uses the study unit as its section.
- **Correct answer:** read from "Correct Answer Explanation for X" and checked against the option marked "correct". A
  question that fails the check is left out and counted on screen, never guessed.
- **Ready:** the lower end of a 95% one-sided Wilson range is at or above the target. "Almost" means the score itself is at
  or above the target. Under 10 answers means "Not enough yet".
- **Retest:** a wrong or Unsure answer opens a question. Right and Sure on two different days closes it.
- **Streak:** days in a row with at least one finished set. Today does not break it until it is over.
- **Storage:** one record in the browser database. A backup file holds the bank and the progress together.

## Tasks

1. `src/core/hock.ts` `parseHock(text)` and `src/core/pdf.ts` `pdfText(data)`. Test: made-up sample text, then the real bank.
2. `src/core/pick.ts` `pickNext`, `pickRetest`. Test: finish a 1,370-question bank with no repeat.
3. `src/core/score.ts` `scoreOf`, `verdict`, `openMistakes`, `streak`. Test: hand-calculated values.
4. `src/store.ts` save, load, backup, restore. Test: round trip, and a damaged file is refused.
5. `src/ui` screens from the mock-up: import, home, question, results, topics, settings. Test: one full set in a browser.

## What could go wrong

- The same PDF is uploaded twice: no duplicates, and progress is kept.
- A "Q only" PDF or any other PDF is uploaded: a clear message, and nothing changes.
- The page is closed halfway through a set: it resumes with the answers kept.
- A set is submitted with questions unanswered: it says how many are left.
- Two tabs are open: a second submit of the same set does not count twice.
