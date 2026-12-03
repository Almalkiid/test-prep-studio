import "./app.css";

import { render } from "preact";
import { useEffect, useLayoutEffect, useState } from "preact/hooks";

import { pickNext, pickRetest } from "../core/pick";
import { answeredToday, openMistakes, percent, scoreOf, streak, topicRows, verdict } from "../core/score";
import { finishSet, newSet, readBackup, setAnswer, unanswered } from "../core/session";
import type { Bank, CurrentSet, Progress, Settings } from "../core/types";
import { changeProgress, load, restore } from "../store";
import { loadPdfs } from "./load-files";
import { Bar, FileButton, Icon, IconButton, Pill, Ring, tone } from "./parts";

const go = (route: string) => { location.hash = route; scrollTo(0, 0); };
const n = (value: number) => value.toLocaleString("en");
const letter = (i: number) => "ABCDEFGH"[i];

interface Ctx {
    bank: Bank;
    progress: Progress;
    change: (f: (p: Progress) => Progress) => Promise<Progress>;
    reload: () => Promise<void>;
    notice: string;
    setNotice: (text: string) => void;
}

function App() {
    const [data, setData] = useState<{ bank: Bank | null; progress: Progress } | null>(null);
    const [route, setRoute] = useState(location.hash.slice(1));
    // Kept here, so a message outlives the screen that caused it
    const [notice, setNotice] = useState("");
    const reload = async () => setData(await load());
    useEffect(() => {
        void reload();
        const onHash = () => { setRoute(location.hash.slice(1)); setNotice(""); };
        const onShow = () => document.visibilityState === "visible" && void reload();
        addEventListener("hashchange", onHash);
        document.addEventListener("visibilitychange", onShow);
        return () => { removeEventListener("hashchange", onHash); document.removeEventListener("visibilitychange", onShow); };
    }, []);
    if (data === null) return null;
    if (data.bank === null) return <Welcome reload={reload} notice={notice} setNotice={setNotice} />;
    const change: Ctx["change"] = async (f) => {
        const progress = await changeProgress(f);
        setData((d) => (d === null ? d : { ...d, progress }));
        return progress;
    };
    const ctx: Ctx = { bank: data.bank, progress: data.progress, change, reload, notice, setNotice };
    if (route === "question" && data.progress.current !== null) return <QuestionScreen {...ctx} set={data.progress.current} />;
    if (route === "results" && data.progress.last !== null) return <Results {...ctx} set={data.progress.last} />;
    if (route === "settings") return <SettingsScreen {...ctx} />;
    const section = route.startsWith("topics/") ? data.bank.sections[Number(route.slice(7))] : undefined;
    if (section !== undefined) return <Topics {...ctx} section={section.name} />;
    return <Home {...ctx} />;
}

type Loading = Pick<Ctx, "reload" | "notice" | "setNotice">;

const Notice = ({ text }: { text: string }) =>
    text === "" ? null : <p class="note" role="status" style={{ whiteSpace: "pre-line" }}>{text}</p>;

function Loader({ reload, notice, setNotice, first }: Loading & { first: boolean }) {
    const [busy, setBusy] = useState(false);
    const run = async (work: () => Promise<string>) => {
        setBusy(true);
        try { setNotice(await work()); } catch { setNotice("That did not work. Nothing was changed."); }
        setBusy(false);
        await reload();
    };
    return (
        <>
            <FileButton id="pdfs" accept=".pdf" multiple class={first ? "main" : "plain"} disabled={busy}
                onFiles={(files) => void run(() => loadPdfs(files, setNotice))}>{first ? "Choose PDFs" : "Add PDFs"}</FileButton>
            <FileButton id="backup" accept=".json" class="plain" disabled={busy} onFiles={([file]) => void run(async () => {
                const backup = readBackup(await file.text());
                if (backup === null) return "That is not a Test Prep Studio backup. Nothing was changed.";
                await restore(backup);
                return "Backup restored.";
            })}>{first ? "Open a backup" : "Restore a backup"}</FileButton>
            <Notice text={notice} />
        </>
    );
}

const Welcome = (loading: Loading) => (
    <main class="page">
        <div class="grow" />
        <h1>Test Prep Studio</h1>
        <p class="muted" style={{ fontSize: 15 }}>Load your question bank to start. Choose the PDFs that show the answers.</p>
        <Loader {...loading} first />
        <div class="grow" />
    </main>
);

async function start(ctx: Ctx, kind: CurrentSet["kind"]) {
    await ctx.change((p) => {
        if (p.current !== null) return p;
        const ids = kind === "new"
            ? pickNext(ctx.bank, p.attempts, p.settings.setSize)
            : pickRetest(ctx.bank, p.attempts, p.settings.setSize, Date.now());
        return ids.length === 0 ? p : { ...p, current: newSet(kind, ids) };
    });
    go("question");
}

function Home(ctx: Ctx) {
    const { bank, progress } = ctx;
    const now = Date.now();
    const score = scoreOf(bank.questions, progress.attempts);
    const total = bank.questions.length;
    const left = total - score.total;
    const mistakes = pickRetest(bank, progress.attempts, total, now).length;
    const hour = new Date().getHours();
    const set = progress.current;
    const next = Math.min(progress.settings.setSize, left);
    return (
        <main class="page">
            <div class="row">
                <div class="stack">
                    <h1>Good {hour < 12 ? "morning" : hour < 18 ? "afternoon" : "evening"}</h1>
                    <span class="muted">{bank.name}</span>
                </div>
                <IconButton name="settings" label="Settings" onClick={() => go("settings")} />
            </div>
            <Notice text={ctx.notice} />
            <section class="card">
                <div class="row" style={{ justifyContent: "flex-start", gap: 16 }}>
                    <Ring value={Math.floor((score.total / total) * 100)} color="var(--accent)" />
                    <div class="stack">
                        <span class="muted">Question bank</span>
                        <span class="big">{n(score.total)} <small>/ {n(total)}</small></span>
                        <span class="muted">{left === 0 ? "Bank finished" : `${n(left)} questions left`}</span>
                    </div>
                </div>
                {set !== null
                    ? <button class="main" onClick={() => go("question")}>Continue, {set.ids.length - unanswered(set)} of {set.ids.length} answered</button>
                    : left > 0 && <button class="main" onClick={() => void start(ctx, "new")}>Next {next} question{next === 1 ? "" : "s"}</button>}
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
    const move = (index: number) => { void edit((s) => ({ ...s, index })); scrollTo(0, 0); };
    const choose = (chosen: number) => void edit((s) => setAnswer(s, s.index, { chosen }));

    // Not useEffect: that starts after the question is drawn, and a quick key press would be lost
    useLayoutEffect(() => {
        const onKey = (e: KeyboardEvent) => {
            if (e.metaKey || e.ctrlKey || e.altKey) return;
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
                {set.index > 0 ? <IconButton name="back" label="Previous question" onClick={() => move(set.index - 1)} /> : <span style={{ width: 44 }} />}
            </div>
            <div class="steps">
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
    const target = progress.settings.target;
    const left = bank.questions.length - overall.total;
    const retest = openMistakes(progress.attempts, Date.now()).length;
    return (
        <main class="page">
            <div class="row"><h1>Results</h1><IconButton name="close" label="Close" onClick={() => go("")} /></div>
            <section class="card row" style={{ flexDirection: "row", justifyContent: "flex-start" }}>
                <Ring value={value} color={value >= target * 100 ? "var(--green)" : "var(--orange)"} />
                <div class="stack">
                    <span class="big">{right} of {items.length} right</span>
                    <span class="muted">{items.length - right} wrong, {unsure.length} right but unsure</span>
                </div>
            </section>
            <section class="card" style={{ gap: 13 }}>
                <div class="row"><b>Your score now</b><b>{percent(overall)}% of {n(overall.total)}</b></div>
                {set.kind === "retest" && <span class="muted">A retest does not change your score.</span>}
                {bank.sections.map((s) => {
                    const own = scoreOf(bank.questions.filter((q) => q.section === s.name), progress.attempts);
                    return own.total === 0 ? null : (
                        <div class="stack" style={{ gap: 6 }} key={s.name}>
                            <div class="row"><span>{s.name}</span><b>{percent(own)}%</b></div>
                            <Bar value={percent(own)} tone={tone(verdict(own, target))} />
                        </div>
                    );
                })}
            </section>
            {review.length > 0 && <h2>To review</h2>}
            {review.map(({ q, chosen, right: ok }) => (
                <section class="card mistake" key={q.id}>
                    <b>{q.text}</b>
                    {!ok && <p class="note bad">You chose {letter(chosen!)}. {q.options[chosen!]}</p>}
                    <p class="note good">Correct: {letter(q.answer)}. {q.options[q.answer]}</p>
                    <p>{q.explanation}</p>
                    <span class="muted">{q.unit}</span>
                </section>
            ))}
            <div class="grow" />
            {left > 0
                ? <button class="main" onClick={() => void start(ctx, "new")}>Next {Math.min(progress.settings.setSize, left)} questions</button>
                : <button class="main" onClick={() => (retest > 0 ? void start(ctx, "retest") : go(""))}>{retest > 0 ? "Retest my mistakes" : "Done"}</button>}
        </main>
    );
}

function Topics({ bank, progress, section }: Ctx & { section: string }) {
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
            <section class="card list">
                {topicRows(bank, section, progress.attempts).map((row) => {
                    const v = verdict(row, target);
                    const few = v === "Not enough yet";
                    return (
                        <div class="stack" style={{ gap: 8, justifyContent: "center", minHeight: 82 }} key={row.topic}>
                            <div class="row"><b>{row.topic}</b><span class={few ? "muted" : ""} style={{ flex: "none" }}>{few ? v : `${percent(row)}%`}</span></div>
                            <Bar value={few ? 0 : percent(row)} tone={tone(v)} />
                            <span class="muted">{row.total === 0 ? "Not started" : `${row.right} right of ${row.total}`}</span>
                        </div>
                    );
                })}
            </section>
        </main>
    );
}

function SettingsScreen(ctx: Ctx) {
    const { bank, progress, change } = ctx;
    const pick = (key: keyof Settings, label: string, values: number[], show: (v: number) => string) => (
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
                {pick("setSize", "Questions in a set", [5, 10, 20, 50], String)}
                {pick("dailyGoal", "Daily target", [10, 20, 30, 50, 100], String)}
                {pick("target", "Score target", [0.7, 0.75, 0.8, 0.85, 0.9], (v) => `${Math.round(v * 100)}%`)}
            </section>
            <h2>Question bank</h2>
            <Loader {...ctx} first={false} />
            <h2>Backup</h2>
            <p class="muted">One file with your questions and progress. Restoring it replaces what is on this device.</p>
            <button class="plain" onClick={save}>Save a backup</button>
        </main>
    );
}

render(<App />, document.getElementById("app")!);
