# iPhone home page: design

Status: approved 2026-12-23, from drawings of the folding iPhone closed and open.

## Why

With five subjects the page was five equal cards. Only three fitted, the next exam was not first, and questions could not be
started from it.

## Goals

- One tap from opening the app to answering.
- How far the exam is, how today is going, and every subject, without scrolling on the closed folding iPhone.

## Approaches

| Way | For | Against |
|---|---|---|
| **The subject in use as one big card, the others in a list (chosen)** | Fastest way to the questions | The list says less about each subject |
| Subjects grouped by exam | Tidy with many banks | Plain, and nothing stands out |

## The page

- **Week:** a tick for each day of this week with an answer in any subject, and today's answers in all subjects against the big
  card's daily target.
- **Big card:** the subject practised last. Before that, "CIA Part 2". It shows the estimated exam score against the pass mark,
  or the questions done until there is one, or the share right where the exam's weights are not known.
- **Its buttons:** the next questions and the mistakes to retest, or only Continue when a set is unfinished. The rest of the
  card opens the subject. The first set asks for its size and topics first, as on the subject's page.
- **List:** subjects used most recently first, then the same exam part as the big card, then by name. The badge is the exam part, and its ring
  is how much of the bank is done. One colour for each exam part.
- **Two pages:** the card on the left, the list on the right.
- **Top buttons:** choose the big card's questions, and add a subject. On the folding iPhone they are in the empty strip on the right.

## Not changed

Every other screen, the saved files, and the web app.

## Steps

1. Rules in `Core/Home.swift` with tests: which subject leads, the order of the others, the days of the week.
2. The page in `UI/SubjectsView.swift`, out of `RootView.swift`.
3. The walk-through starts a set from the page. Then the folding iPhone closed and open, very large text, and dark mode.
