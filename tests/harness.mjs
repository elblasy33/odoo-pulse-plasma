// Loads the plasmoid's QML JavaScript libraries into node (strips .pragma/.import lines,
// provides XMLHttpRequest) so the Odoo adapter and cards can be tested without Plasma.
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const codeDir = path.join(here, "..", "package", "contents", "code");

class XMLHttpRequest {
    constructor() { this.readyState = 0; this.status = 0; this.responseText = ""; this.headers = {}; this.timeout = 0; }
    open(method, url) { this.method = method; this.url = url; this.readyState = 1; }
    setRequestHeader(k, v) { this.headers[k] = v; }
    send(body) {
        const ctrl = new AbortController();
        const timer = this.timeout ? setTimeout(() => ctrl.abort(), this.timeout) : null;
        fetch(this.url, { method: this.method, headers: this.headers, body, signal: ctrl.signal })
            .then(async (r) => { this.status = r.status; this.responseText = await r.text(); })
            .catch((e) => {
                this.status = 0;
                if (e.name === "AbortError" && this.ontimeout) { this.readyState = 4; this.ontimeout(); return; }
            })
            .finally(() => {
                if (timer) clearTimeout(timer);
                if (this.readyState === 4) return;
                this.readyState = 4;
                this.onreadystatechange && this.onreadystatechange();
            });
    }
}

function load(file, ctx) {
    const src = fs.readFileSync(path.join(codeDir, file), "utf8")
        .split("\n").map((l) => (/^\s*\.(pragma|import)\b/.test(l) ? "" : l)).join("\n");
    const sandbox = vm.createContext({ XMLHttpRequest, Promise, console, Date, Math, JSON, ...ctx });
    vm.runInContext(src, sandbox, { filename: file });
    return sandbox;
}

export function loadLibs() {
    const Period = load("period.js");
    const Odoo = load("odoo.js");
    const Cards = load("cards.js", { Period, Odoo });
    return { Period, Odoo, Cards };
}
