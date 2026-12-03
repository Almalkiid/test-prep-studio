import type { ComponentChildren } from "preact";

import type { Verdict } from "../core/score";

const PATHS = {
    close: "M6 6l12 12M18 6 6 18", back: "M19 12H5M11 6l-6 6 6 6", next: "m9 6 6 6-6 6",
    retest: "M4 12a8 8 0 1 0 2.5-5.8M4 4v5h5",
    settings: "M4 7h10M18 7h2M4 17h2M10 17h10M18 7a2 2 0 1 0-4 0 2 2 0 0 0 4 0M10 17a2 2 0 1 0-4 0 2 2 0 0 0 4 0",
};

export const Icon = ({ name }: { name: keyof typeof PATHS }) => (
    <svg aria-hidden="true" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"
        stroke-linecap="round" stroke-linejoin="round"><path d={PATHS[name]} /></svg>
);

export const IconButton = (p: { name: keyof typeof PATHS; label: string; onClick: () => void }) => (
    <button class="icon" aria-label={p.label} onClick={p.onClick}><Icon name={p.name} /></button>
);

export function Ring({ value, color }: { value: number; color: string }) {
    const around = 2 * Math.PI * 34;
    return (
        <svg class="ring" role="img" aria-label={`${value} percent`} width="80" height="80" viewBox="0 0 80 80">
            <circle cx="40" cy="40" r="34" fill="none" stroke="var(--track)" stroke-width="8" />
            {value > 0 && <circle cx="40" cy="40" r="34" fill="none" stroke={color} stroke-width="8" stroke-linecap="round"
                stroke-dasharray={`${(around * value) / 100} ${around}`} transform="rotate(-90 40 40)" />}
            <text x="40" y="46" text-anchor="middle" font-size="17">{value}%</text>
        </svg>
    );
}

export const tone = (v: Verdict) => ({ Ready: "good", Almost: "ok", "Not yet": "low", "Not enough yet": "" })[v];
export const Pill = ({ verdict }: { verdict: Verdict }) => <span class={`pill ${tone(verdict)}`}>{verdict}</span>;
export const Bar = ({ value, tone }: { value: number; tone: string }) => (
    <div class={`bar ${tone}`}><i style={{ width: `${value}%` }} /></div>
);

export function Choices<T extends string | number>(p: { label: string; value: T; options: [T, string][]; onPick: (value: T) => void }) {
    return (
        <div class="stack" role="group" aria-label={p.label} style={{ gap: "8px" }}>
            <b>{p.label}</b>
            <div class="choices">
                {p.options.map(([value, text]) => (
                    <button key={value} aria-pressed={value === p.value} onClick={() => p.onPick(value)}>{text}</button>
                ))}
            </div>
        </div>
    );
}

export function FileButton(p: {
    id: string; accept: string; multiple?: boolean; class: string; disabled?: boolean;
    onFiles: (files: File[]) => void; children: ComponentChildren;
}) {
    return (
        <div>
            <input class="file" id={p.id} type="file" accept={p.accept} multiple={p.multiple} disabled={p.disabled}
                onChange={(e) => {
                    const files = [...(e.currentTarget.files ?? [])];
                    e.currentTarget.value = "";
                    if (files.length > 0) p.onFiles(files);
                }} />
            <label class={p.class} for={p.id}>{p.children}</label>
        </div>
    );
}
