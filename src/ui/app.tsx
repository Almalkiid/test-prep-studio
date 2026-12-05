import { type ComponentChildren, render } from "preact";
import { useEffect, useLayoutEffect, useState } from "preact/hooks";

import { instructions, readCreated } from "../core/created";
import type { PdfReader } from "../core/pdf";
import { pickNext, pickRetest, topicKey, unseenIn } from "../core/pick";
import { answeredToday, examScore, firstAnswers, openMistakes, percent, scoreOf, streak, topicRows, verdict } from "../core/score";
import { answered, finishSet, newSet, readBackup, setAnswer, unanswered } from "../core/session";
import type { CurrentSet, Mix, Progress, Question } from "../core/types";
import { addQuestions, changeProgress, load, openBackup, restore, type Subject } from "../store";
import { loadPdfs } from "./load-files";
import { Bar, Bloom, Choices, FileButton, Icon, IconButton, Pill, tone } from "./parts";

/** What the app needs from the place it runs in: a web page, or a tab in Obsidian. */
export interface Host {
    route(): string;
    /** `quiet` changes the route without telling the listener */
    go(route: string, quiet?: boolean): void;
    listen(changed: () => void): () => void;
    toTop(): void;
    /** Whether key presses are meant for the app */
    hasKeys(): boolean;
    pdfReader(): Promise<PdfReader>;
    /** In Obsidian the notes are the backup */
    savesInNotes: boolean;
    /** Opens the flashcards for a topic, in Obsidian. False when there are none. */
    studyCards?(unit: string, topic: string): Promise<boolean>;
}
let host: Host;

export function mount(root: Element, place: Host): () => void {
    host = place;
    render(<App />, root);
    return () => render(null, root);
}

/** Where the subject on screen lives. Its screens give routes without it. */
let base = "";
const baseOf = (id: string) => `s/${encodeURIComponent(id)}/`;
const goTo = (route: string) => { host.go(route); host.toTop(); };
const go = (route: string) => goTo(base + route);
const n = (value: number) => value.toLocaleString("en");
const questions = (value: number) => `${n(value)} question${value === 1 ? "" : "s"}`;
/** Each subject keeps its own colours. */
const hue = (id: string) => `hue${[...id].reduce((sum, c) => sum + c.charCodeAt(0), 0) % 4}`;
/** Right or wrong for each question answered, oldest first. */
const marksOf = (all: Question[], { attempts }: Progress) => {
    const ids = new Set(all.map((q) => q.id));
    return [...firstAnswers(attempts).values()].filter((a) => ids.has(a.id)).map((a) => a.right);
};
const DAILY = [10, 20, 30, 50, 100];
const letter = (i: number) => "ABCDEFGH"[i];

interface Loading {
    reload: () => Promise<void>;
    notice: string;
    setNotice: (text: string) => void;
}

interface Ctx extends Loading, Subject {
    change: (f: (p: Progress) => Progress) => Promise<Progress>;
}

function App() {
    const [subjects, setSubjects] = useState<Subject[] | null>(null);
    const [route, setRoute] = useState(host.route());
    // Kept here, so a message outlives the screen that caused it
    const [notice, setNotice] = useState("");
    const reload = async () => { setSubjects(await load()); setRoute(host.route()); };
    useEffect(() => {
        void reload();
        const stop = host.listen(() => { setRoute(host.route()); setNotice(""); });
        const onShow = () => document.visibilityState === "visible" && void reload();
        document.addEventListener("visibilitychange", onShow);
        return () => { stop(); document.removeEventListener("visibilitychange", onShow); };
    }, []);
    if (subjects === null) return null;
    const loading: Loading = { reload, notice, setNotice };
    const [place, name = "", screen = "", part] = route.split("/");
    const subject = subjects.find((s) => s.id === decodeURIComponent(name));
    if (place === "create") return <Create {...loading} name={subject?.bank.name ?? ""} />;
    if (place === "new" || subjects.length === 0) return <NewSubject {...loading} first={subjects.length === 0} />;
    if (place !== "s" || subject === undefined) return <Subjects subjects={subjects} notice={notice} />;

    base = baseOf(subject.id);
    const change: Ctx["change"] = async (f) => {
        const progress = await changeProgress(subject.id, f);
        setSubjects((all) => all?.map((s) => (s.id === subject.id ? { ...s, progress } : s)) ?? null);
        return progress;
    };
    const ctx: Ctx = { ...subject, ...loading, change };
    if (screen === "question" && ctx.progress.current !== null) return <QuestionScreen {...ctx} set={ctx.progress.current} />;
    if (screen === "results" && ctx.progress.last !== null) return <Results {...ctx} set={ctx.progress.last} />;
    if (screen === "setup") return <Setup {...ctx} />;
    if (screen === "settings") return <SettingsScreen {...ctx} />;
    const section = screen === "topics" ? ctx.bank.sections[Number(part)] : undefined;
    if (section !== undefined) return <Topics {...ctx} section={section.name} />;
    return <Home {...ctx} />;
}

function Subjects({ subjects, notice }: { subjects: Subject[]; notice: string }) {
    const hour = new Date().getHours();
    return (
        <main class="page">
            <div class="stack">
                <h1>Good {hour < 12 ? "morning" : hour < 18 ? "afternoon" : "evening"}</h1>
                <span class="muted">Your subjects</span>
            </div>
            <Notice text={notice} />
            {subjects.map(({ id, bank, progress }) => {
                const score = scoreOf(bank.questions, progress.attempts);
                return (
                    <button class={`hero subject ${hue(id)}`} key={id} onClick={() => goTo(baseOf(id))}>
                        <Bloom total={bank.questions.length} marks={marksOf(bank.questions, progress)} />
                        <b>{bank.name}</b>
                        <span class="stack">
                            <span class="big">{score.total === 0 ? "Not started" : `Score ${percent(score)}%`}</span>
                            <span class="muted">{n(score.total)} of {questions(bank.questions.length)}</span>
                        </span>
                    </button>
                );
            })}
            <button class="plain with-icon" onClick={() => goTo("new")}><Icon name="add" />New subject</button>
        </main>
    );
}

/** Goes to a subject that was just filled: a new one opens on the choices. Quietly, so the message stays. */
async function openSubject(id: string, { reload }: Loading) {
    const progress = (await load()).find((s) => s.id === id)?.progress;
    host.go(baseOf(id) + (progress?.attempts.length === 0 ? "setup" : ""), true);
    host.toTop();
    await reload();
}

/** Opens the flashcards for a topic. Only in Obsidian, where they are. */
function StudyCards({ unit, topic, setNotice }: { unit: string; topic: string; setNotice: (text: string) => void }) {
    const study = host.studyCards;
    if (study === undefined) return null;
    const open = async () => {
        const found = await study(unit, topic).catch(() => false);
        setNotice(found ? "" : `No flashcards found for ${unit.replace("Study Unit", "Unit")}.`);
    };
    return <button class="link" style={{ alignSelf: "flex-start" }} onClick={() => void open()}>Study these cards</button>;
}

const Notice = ({ text }: { text: string }) =>
    text === "" ? null : <p class="note" role="status" style={{ whiteSpace: "pre-line" }}>{text}</p>;

/** Runs one job at a time, and says what happened. */
function useWork({ setNotice }: Loading) {
    const [busy, setBusy] = useState(false);
    const run = async (work: () => Promise<string>) => {
        setBusy(true);
        try { setNotice(await work()); } catch { setNotice("That did not work. Nothing was changed."); }
        setBusy(false);
    };
    return { busy, run };
}

const NOT_A_BACKUP = "That is not a Test Prep Studio question file. Nothing was changed.";

function NewSubject({ first, ...loading }: Loading & { first: boolean }) {
    const { busy, run } = useWork(loading);
    return (
        <main class="page">
            {!first && <IconButton name="back" label="Back" onClick={() => goTo("")} />}
            <h1>{first ? "Test Prep Studio" : "New subject"}</h1>
            <Notice text={loading.notice} />
            <section class="card">
                <span class="emblem"><Icon name="file" /></span>
                <div class="stack"><h2>Load questions</h2><span class="muted">HOCK PDFs that show the answers, or a Test Prep Studio question file.</span></div>
                <FileButton id="pdfs" accept=".pdf" multiple class="main" disabled={busy} onFiles={(files) => void run(async () => {
                    const { id, message } = await loadPdfs(await host.pdfReader(), files, loading.setNotice);
                    if (id !== null) await openSubject(id, loading);
                    return message;
                })}>Choose PDFs</FileButton>
                <FileButton id="backup" accept=".json" class="plain" disabled={busy} onFiles={([file]) => void run(async () => {
                    const backup = readBackup(await file.text());
                    if (backup === null) return NOT_A_BACKUP;
                    await openSubject(await openBackup(backup), loading);
                    return `${questions(backup.bank.questions.length)} loaded.`;
                })}>Open a question file</FileButton>
            </section>
            <section class="card">
                <span class="emblem"><Icon name="spark" /></span>
                <div class="stack"><h2>Create questions</h2><span class="muted">From any book, with ChatGPT or Claude.</span></div>
                <button class="plain" onClick={() => goTo("create")}>Create from a book</button>
            </section>
        </main>
    );
}

function Create({ name: subject, ...loading }: Loading & { name: string }) {
    const [name, setName] = useState(subject);
    const [count, setCount] = useState(20);
    const [reply, setReply] = useState("");
    const [copied, setCopied] = useState(false);
    const { busy, run } = useWork(loading);
    const title = name.trim();
    const copy = () => run(async () => {
        await navigator.clipboard.writeText(instructions(title, count));
        setCopied(true);
        return "";
    });
    const add = () => run(async () => {
        const { questions: found, skipped } = readCreated(reply);
        if (found.length === 0) return "No questions found. Paste the whole reply.";
        await openSubject(await addQuestions(title, found), loading);
        return `${questions(found.length)} added.${skipped > 0 ? ` ${skipped} could not be read.` : ""}`;
    });
    return (
        <main class="page">
            <IconButton name="back" label="Back" onClick={() => goTo(subject === "" ? "new" : `${base}settings`)} />
            <h1>Create questions</h1>
            <Notice text={loading.notice} />
            <section class="card">
                <label class="stack" style={{ gap: "8px" }}><b>Subject name</b>
                    <input class="text" value={name} maxLength={80} placeholder="For example, CFA Level 1" disabled={subject !== ""}
                        onInput={(e) => { setName(e.currentTarget.value); setCopied(false); }} /></label>
                <Choices label="How many questions" value={count} onPick={(v) => { setCount(v); setCopied(false); }}
                    options={[10, 20, 30, 50].map((v) => [v, String(v)])} />
                <button class="main" disabled={busy || title === ""} onClick={() => void copy()}>{copied ? "Copied" : "1. Copy the instructions"}</button>
            </section>
            <section class="card">
                <p><b>2. Open ChatGPT or Claude.</b> Attach your book, paste the instructions and send.</p>
                <label class="stack" style={{ gap: "8px" }}><b>3. Paste the reply here</b>
                    <textarea class="text" rows={5} value={reply} onInput={(e) => setReply(e.currentTarget.value)} /></label>
                <button class="main" disabled={busy || title === "" || reply.trim() === ""} onClick={() => void add()}>Add questions</button>
            </section>
        </main>
    );
}

async function start(ctx: Ctx, kind: CurrentSet["kind"], drop: CurrentSet | null = null) {
    await ctx.change((p) => {
        if (answered(p.current) > 0 && p.current?.ids.join() !== drop?.ids.join()) return p;
        const ids = kind === "new"
            ? pickNext(ctx.bank, p.attempts, p.settings)
            : pickRetest(ctx.bank, p.attempts, p.settings.setSize, Date.now());
        return ids.length === 0 ? p : { ...p, current: newSet(kind, ids) };
    });
    go("question");
}

/** Starts the next set in one tap with the choices made last time, or asks when there are none to use. */
function NextSet(ctx: Ctx) {
    const { attempts, settings } = ctx.progress;
    const next = Math.min(settings.setSize, unseenIn(ctx.bank, attempts, settings.topics).length);
    if (attempts.length === 0 || next === 0) return <button class="main" onClick={() => go("setup")}>Choose questions</button>;
    return (
        <>
            <button class="main" onClick={() => void start(ctx, "new")}>Next {questions(next)}</button>
            <button class="plain" onClick={() => go("setup")}>Change questions</button>
        </>
    );
}

function Setup(ctx: Ctx) {
    const { bank, progress } = ctx;
    const saved = progress.settings;
    const all = [...new Set(bank.questions.map(topicKey))];
    const known = saved.topics.filter((key) => all.includes(key));
    const [size, setSize] = useState(saved.setSize);
    const [mix, setMix] = useState<Mix>(saved.mix);
    const [daily, setDaily] = useState(saved.dailyGoal);
    const [ticked, setTicked] = useState(new Set(known.length === 0 ? all : known));
    const [open, setOpen] = useState(bank.sections.map((s) => s.name));
    const unseen = unseenIn(bank, progress.attempts, []);
    const ready = Math.min(size, unseen.filter((q) => ticked.has(topicKey(q))).length);
    const dropped = answered(progress.current);
    const tick = (keys: string[], on: boolean) => {
        const next = new Set(ticked);
        for (const key of keys) if (on) next.add(key); else next.delete(key);
        setTicked(next);
    };
    /** A tick box for a section, unit or topic, which can open to show what is inside it. */
    const row = (id: string, name: string, inside: Question[], level: number, parts = 0, part = "", children?: () => ComponentChildren) => {
        const keys = [...new Set(inside.map(topicKey))];
        const on = keys.filter((key) => ticked.has(key)).length;
        const left = unseen.filter((q) => keys.includes(topicKey(q))).length;
        const shown = open.includes(id);
        return (
            <div key={id}>
                <div class={`row level${level}`}>
                    <label class="tick">
                        <input type="checkbox" checked={on === keys.length} onChange={() => tick(keys, on !== keys.length)}
                            ref={(box) => { if (box !== null) box.indeterminate = on > 0 && on < keys.length; }} />
                        <span class="stack">{level === 0 ? <b>{name}</b> : name}<span class="muted">{n(left)} left</span></span>
                    </label>
                    {children !== undefined && (
                        <button class="link" aria-expanded={shown} aria-label={`${shown ? "Hide" : "Show"} the ${part}s in ${name}`}
                            onClick={() => setOpen(shown ? open.filter((x) => x !== id) : [...open, id])}>
                            {parts} {part}{parts === 1 ? "" : "s"}<Icon name="next" /></button>
                    )}
                </div>
                {shown && children?.()}
            </div>
        );
    };
    const begin = async () => {
        const topics = ticked.size === all.length ? [] : [...ticked];
        await ctx.change((p) => ({ ...p, settings: { ...p.settings, setSize: size, mix, topics, dailyGoal: daily } }));
        await start(ctx, "new", progress.current);
    };
    return (
        <main class="page">
            <IconButton name="back" label="Back" onClick={() => go("")} />
            <h1>Choose questions</h1>
            <Notice text={ctx.notice} />
            <section class="card">
                <Choices label="How many questions" value={size} onPick={setSize} options={[5, 10, 20, 50, 100].map((v) => [v, String(v)])} />
                <Choices label="Daily target" value={daily} onPick={setDaily} options={DAILY.map((v) => [v, String(v)])} />
                <Choices label="Mix" value={mix} onPick={setMix} options={[["exam", "Like the exam"], ["equal", "Equal"], ["random", "Random"]]} />
                <span class="muted">{{
                    exam: "Bigger exam sections give more questions.",
                    equal: "The same number from each one you tick below.",
                    random: "Any questions from what you tick below.",
                }[mix]}</span>
            </section>
            <div class="row">
                <h2>Topics</h2>
                <button class="link" onClick={() => tick(all, ticked.size !== all.length)}>{ticked.size === all.length ? "Clear all" : "Select all"}</button>
            </div>
            <section class="card list">
                {bank.sections.map((s) => {
                    const inSection = bank.questions.filter((q) => q.section === s.name);
                    const units = [...new Set(inSection.map((q) => q.unit))].sort((a, b) => a.localeCompare(b, "en", { numeric: true }));
                    const topicRows = (inUnit: Question[], level: number) => [...new Set(inUnit.map((q) => q.topic))].map((topic) =>
                        row(`${s.name}\n${topic}`, topic, inUnit.filter((q) => q.topic === topic), level));
                    const topicCount = (inUnit: Question[]) => new Set(inUnit.map((q) => q.topic)).size;
                    if (units.length === 1) {
                        return row(s.name, s.name, inSection, 0, topicCount(inSection), "topic", () => topicRows(inSection, 1));
                    }
                    return row(s.name, s.name, inSection, 0, units.length, "unit", () => units.map((unit) => {
                        const inUnit = inSection.filter((q) => q.unit === unit);
                        return row(`${s.name}\n${unit}\n`, unit.replace("Study Unit", "Unit"), inUnit, 1, topicCount(inUnit), "topic",
                            () => topicRows(inUnit, 2));
                    }));
                })}
            </section>
            <div class="grow" />
            <div class="foot">
                {dropped > 0 && <p class="note">This replaces your unfinished set. Its {dropped} answer{dropped === 1 ? "" : "s"} will not count.</p>}
                <button class="main" disabled={ready === 0} onClick={() => void begin()}>
                    {ready > 0 ? `Start ${questions(ready)}` : ticked.size === 0 ? "Choose a topic" : "No new questions left here"}</button>
            </div>
        </main>
    );
}

const ExamScore = ({ points }: { points: number }) => (
    <div class="exam"><span class="huge">{points}</span><span class="muted">Estimated exam score<br />{points >= 600 ? "Pass" : "Below the pass mark"}. 600 of 750 passes</span></div>
);

function Home(ctx: Ctx) {
    const { bank, progress } = ctx;
    const now = Date.now();
    const score = scoreOf(bank.questions, progress.attempts);
    const total = bank.questions.length;
    const left = total - score.total;
    const exam = examScore(bank, progress.attempts);
    const mistakes = pickRetest(bank, progress.attempts, total, now).length;
    // A set with no answers yet has nothing to continue
    const set = answered(progress.current) > 0 ? progress.current : null;
    return (
        <main class="page">
            <div class="row">
                <IconButton name="back" label="All subjects" onClick={() => goTo("")} />
                <IconButton name="settings" label="Settings" onClick={() => go("settings")} />
            </div>
            <Notice text={ctx.notice} />
            <section class={`hero ${hue(ctx.id)}`}>
                <Bloom total={total} marks={marksOf(bank.questions, progress)} />
                <div class="stack">
                    <h1>{bank.name}</h1>
                    <span class="muted">{left === 0 ? "Bank finished" : `${n(left)} questions left`}</span>
                </div>
                {score.total > 0 && <div class="key"><span class="right">{n(score.right)} right</span><span class="wrong">{n(score.total - score.right)} wrong</span></div>}
                {typeof exam === "number" && <ExamScore points={exam} />}
                {exam === "more" && <span class="muted">Answer 10 questions in every section to see your estimated exam score.</span>}
                {set !== null
                    ? <>
                        <button class="main" onClick={() => go("question")}>Continue, {answered(set)} of {set.ids.length} answered</button>
                        {left > 0 && <button class="plain" onClick={() => go("setup")}>Change questions</button>}
                    </>
                    : left > 0 && <NextSet {...ctx} />}
            </section>
            <div class="tiles">
                <div><b>{score.total === 0 ? "–" : `${percent(score)}%`}</b>score</div>
                <div><b>{answeredToday(progress.attempts, now)}<small> / {progress.settings.dailyGoal}</small></b>today</div>
                <div><b>{streak(progress.attempts, now)}</b>day streak</div>
            </div>
            {set === null && mistakes > 0 && (
                <button class="retest" onClick={() => void start(ctx, "retest")}>
                    <Icon name="retest" />
                    <span class="stack"><b>Retest my mistakes</b><span class="muted">{n(mistakes)} waiting</span></span>
                    <Icon name="next" />
                </button>
            )}
            <h2>Sections</h2>
            <section class="card list">
                {bank.sections.map((s, i) => {
                    const own = scoreOf(bank.questions.filter((q) => q.section === s.name), progress.attempts);
                    return (
                        <button class="row" key={s.name} onClick={() => go(`topics/${i}`)}>
                            <span class="stack"><b>{s.name}</b>
                                <span class="muted">{own.total === 0 ? "Not started" : `${percent(own)}% of ${n(own.total)}`}</span></span>
                            <Pill verdict={verdict(own, progress.settings.target)} />
                        </button>
                    );
                })}
            </section>
        </main>
    );
}

function QuestionScreen(ctx: Ctx & { set: CurrentSet }) {
    const { bank, set, change } = ctx;
    const question = bank.questions.find((q) => q.id === set.ids[set.index]);
    const answer = set.answers[set.index];
    const last = set.index === set.ids.length - 1;
    const blanks = unanswered(set);
    const edit = (f: (s: CurrentSet) => CurrentSet) =>
        change((p) => (p.current?.ids.join() === set.ids.join() ? { ...p, current: f(p.current) } : p));
    const move = (index: number) => { void edit((s) => ({ ...s, index })); host.toTop(); };
    const choose = (chosen: number) => void edit((s) => setAnswer(s, s.index, { chosen }));

    // Not useEffect: that starts after the question is drawn, and a quick key press would be lost
    useLayoutEffect(() => {
        const onKey = (e: KeyboardEvent) => {
            if (e.metaKey || e.ctrlKey || e.altKey || !host.hasKeys()) return;
            const option = "abcdefgh".indexOf(e.key.toLowerCase());
            if (e.key.length === 1 && option !== -1 && option < (question?.options.length ?? 0)) choose(option);
            if (e.key === "ArrowRight" && !last) move(set.index + 1);
            if (e.key === "ArrowLeft" && set.index > 0) move(set.index - 1);
        };
        addEventListener("keydown", onKey);
        return () => removeEventListener("keydown", onKey);
    });
    if (question === undefined) return null;

    const submit = async () => {
        await change((p) => finishSet(p, set, bank, Date.now()));
        go("results");
    };
    return (
        <main class="page wide">
            <div class="row">
                <IconButton name="close" label="Close" onClick={() => go("")} />
                <b>{set.index + 1} <span class="muted">/ {set.ids.length}</span></b>
                {set.index > 0 ? <IconButton name="back" label="Previous question" onClick={() => move(set.index - 1)} /> : <span style={{ width: "44px" }} />}
            </div>
            <div class="steps" style={{ gap: set.ids.length > 20 ? "1px" : "4px" }}>
                {set.ids.map((id, i) => (
                    <button key={id} aria-label={`Question ${i + 1}`} onClick={() => move(i)}
                        class={i === set.index ? "here" : set.answers[i].chosen !== null ? "done" : ""}><i /></button>
                ))}
            </div>
            <section class="card question">
                <span class="pill ok" style={{ alignSelf: "flex-start" }}>{question.section}</span>
                <h1>{question.text}</h1>
                <div class="options">
                    {question.options.map((text, i) => (
                        <button class="option" key={i} aria-pressed={answer.chosen === i} onClick={() => choose(i)}>
                            <span>{letter(i)}</span><span>{text}</span>
                        </button>
                    ))}
                </div>
            </section>
            <div class="foot">
            <div class="pair">
                <button class="plain sure" aria-pressed={answer.sure} onClick={() => void edit((s) => setAnswer(s, s.index, { sure: true }))}>Sure</button>
                <button class="plain unsure" aria-pressed={!answer.sure} onClick={() => void edit((s) => setAnswer(s, s.index, { sure: false }))}>Unsure</button>
            </div>
            {!last
                ? <button class="main" onClick={() => move(set.index + 1)}>Next</button>
                : blanks > 0
                    ? <button class="main" onClick={() => move(set.answers.findIndex((a) => a.chosen === null))}>{blanks} left to answer</button>
                    : <button class="main" onClick={() => void submit()}>Submit {set.ids.length} answer{set.ids.length === 1 ? "" : "s"}</button>}
            </div>
        </main>
    );
}

function Results(ctx: Ctx & { set: CurrentSet }) {
    const { bank, progress, set } = ctx;
    const items = set.ids.flatMap((id, i) => {
        const q = bank.questions.find((x) => x.id === id);
        return q === undefined ? [] : [{ q, ...set.answers[i], right: set.answers[i].chosen === q.answer }];
    });
    const right = items.filter((x) => x.right).length;
    const unsure = items.filter((x) => x.right && !x.sure);
    const review = [...items.filter((x) => !x.right), ...unsure];
    const value = Math.round((right / Math.max(1, items.length)) * 100);
    const overall = scoreOf(bank.questions, progress.attempts);
    // A set of 100 like the exam is enough for a score of its own
    const exam = set.kind === "retest" ? null : examScore(bank, items.map(({ q, right, sure }) => ({ id: q.id, at: 0, chosen: 0, sure, right })));
    const target = progress.settings.target;
    const left = bank.questions.length - overall.total;
    const retest = openMistakes(progress.attempts, Date.now()).length;
    return (
        <main class="page">
            <div class="row"><h1>Results</h1><IconButton name="close" label="Close" onClick={() => go("")} /></div>
            <section class={`hero result ${hue(ctx.id)}`}>
                <Bloom total={items.length} marks={items.map((x) => x.right)} />
                <span class="huge">{value}%</span>
                <div class="stack">
                    <span class="big">{right} of {items.length} right</span>
                    <span class="muted">{items.length - right} wrong, {unsure.length} right but unsure</span>
                </div>
                {typeof exam === "number" && <ExamScore points={exam} />}
            </section>
            <section class="card" style={{ gap: "13px" }}>
                <div class="row"><b>Your score now</b><b>{percent(overall)}% of {n(overall.total)}</b></div>
                {set.kind === "retest" && <span class="muted">A retest does not change your score.</span>}
                {bank.sections.map((s) => {
                    const own = scoreOf(bank.questions.filter((q) => q.section === s.name), progress.attempts);
                    return own.total === 0 ? null : (
                        <div class="stack" style={{ gap: "6px" }} key={s.name}>
                            <div class="row"><span>{s.name}</span><b>{percent(own)}%</b></div>
                            <Bar value={percent(own)} tone={tone(verdict(own, target))} />
                        </div>
                    );
                })}
            </section>
            <Notice text={ctx.notice} />
            {review.length > 0 && <h2>To review</h2>}
            {review.map(({ q, chosen, right: ok }) => (
                <section class="card mistake" key={q.id}>
                    <b>{q.text}</b>
                    {!ok && <p class="note bad">You chose {letter(chosen!)}. {q.options[chosen!]}</p>}
                    <p class="note good">Correct: {letter(q.answer)}. {q.options[q.answer]}</p>
                    <p>{q.explanation}</p>
                    <span class="muted">{q.unit}</span>
                    <StudyCards unit={q.unit} topic={q.topic} setNotice={ctx.setNotice} />
                </section>
            ))}
            <div class="grow" />
            {left > 0
                ? <NextSet {...ctx} />
                : <button class="main" onClick={() => (retest > 0 ? void start(ctx, "retest") : go(""))}>{retest > 0 ? "Retest my mistakes" : "Done"}</button>}
        </main>
    );
}

function Topics({ bank, progress, section, notice, setNotice }: Ctx & { section: string }) {
    const target = progress.settings.target;
    const own = scoreOf(bank.questions.filter((q) => q.section === section), progress.attempts);
    return (
        <main class="page">
            <IconButton name="back" label="Back" onClick={() => go("")} />
            <div class="row">
                <div class="stack"><h1>{section}</h1>
                    <span class="muted">{percent(own)}% of {n(own.total)}. Target {Math.round(target * 100)}%</span></div>
                <Pill verdict={verdict(own, target)} />
            </div>
            <Notice text={notice} />
            <section class="card list">
                {topicRows(bank, section, progress.attempts).map((row) => {
                    const v = verdict(row, target);
                    const few = v === "Not enough yet";
                    const unit = bank.questions.find((q) => q.section === section && q.topic === row.topic)?.unit ?? "";
                    return (
                        <div class="stack" style={{ gap: "8px", justifyContent: "center", minHeight: "82px" }} key={row.topic}>
                            <div class="row"><b>{row.topic}</b><span class={few ? "muted" : ""} style={{ flex: "none" }}>{few ? v : `${percent(row)}%`}</span></div>
                            <Bar value={few ? 0 : percent(row)} tone={tone(v)} />
                            <span class="muted">{row.total === 0 ? "Not started" : `${row.right} right of ${row.total}`}</span>
                            {(v === "Not yet" || v === "Almost") && <StudyCards unit={unit} topic={row.topic} setNotice={setNotice} />}
                        </div>
                    );
                })}
            </section>
        </main>
    );
}

function SettingsScreen(ctx: Ctx) {
    const { bank, progress, change } = ctx;
    const { busy, run } = useWork(ctx);
    const pick = (key: "dailyGoal" | "target", label: string, values: number[], show: (v: number) => string) => (
        <label class="field">{label}
            <select value={progress.settings[key]} onChange={(e) => {
                const value = Number(e.currentTarget.value);
                void change((p) => ({ ...p, settings: { ...p.settings, [key]: value } }));
            }}>{values.map((v) => <option value={v} key={v}>{show(v)}</option>)}</select>
        </label>
    );
    const save = () => {
        const file = new Blob([JSON.stringify({ app: "test-prep-studio", version: 1, bank, progress })], { type: "application/json" });
        const link = document.createElement("a");
        link.href = URL.createObjectURL(file);
        link.download = `${bank.name} backup.json`;
        link.click();
        setTimeout(() => URL.revokeObjectURL(link.href), 10_000);
    };
    return (
        <main class="page">
            <IconButton name="back" label="Back" onClick={() => go("")} />
            <h1>Settings</h1>
            <section class="card">
                {pick("dailyGoal", "Daily target", DAILY, String)}
                {pick("target", "Score target", [0.7, 0.75, 0.8, 0.85, 0.9], (v) => `${Math.round(v * 100)}%`)}
            </section>
            <Notice text={ctx.notice} />
            <h2>Add questions</h2>
            <FileButton id="pdfs" accept=".pdf" multiple class="plain" disabled={busy} onFiles={(files) => void run(async () => {
                const { message } = await loadPdfs(await host.pdfReader(), files, ctx.setNotice, bank.name);
                await ctx.reload();
                return message;
            })}>Add PDFs</FileButton>
            <button class="plain" onClick={() => goTo(`create/${encodeURIComponent(ctx.id)}`)}>Create from a book</button>
            <h2>Backup</h2>
            {host.savesInNotes
                ? <p class="muted">Your answers are saved in your notes.</p>
                : <>
                    <p class="muted">One file with this subject's questions and progress. Restoring it replaces them on this device.</p>
                    <button class="plain" onClick={save}>Save a backup</button>
                    <FileButton id="backup" accept=".json" class="plain" disabled={busy} onFiles={([file]) => void run(async () => {
                        const backup = readBackup(await file.text());
                        if (backup === null) return NOT_A_BACKUP;
                        if (backup.bank.name !== bank.name) return `That backup is for ${backup.bank.name}. Nothing was changed.`;
                        await restore(ctx.id, backup);
                        await ctx.reload();
                        return "Backup restored.";
                    })}>Restore a backup</FileButton>
                </>}
        </main>
    );
}
