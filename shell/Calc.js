// 啟動器搜尋框的簡易計算機（GNOME 搜尋的計算機那樣）。
// 自己寫的遞迴下降解析器，不用 eval／Function：搜尋字是使用者打的任意文字，不能當程式執行。
// 支援：+ - * / % ^（次方，右結合）、括號、隱含乘法（2(3+4)、2pi）、科學記號（1e3），
// 常數 pi、e，函式 sqrt abs sin cos tan asin acos atan ln log（以 10 為底）exp floor ceil round，
// 後置 ! 階乘；全形符號與 × ÷ 先換成半形。三角函數用弧度。
.pragma library

const constants = { pi: Math.PI, "π": Math.PI, e: Math.E };
// pi 只是近似值，sin(pi) 會算成 1.2e-16 而不是 0；三角函數的結果最大也才 1 左右（tan 例外但不影響），
// 小於 1e-12 的誤差直接當 0，跟 GNOME 的計算機一樣顯示 0。
const trig = f => x => {
    const v = f(x);
    return Math.abs(v) < 1e-12 ? 0 : v;
};
const functions = {
    sqrt: Math.sqrt, "√": Math.sqrt, abs: Math.abs,
    sin: trig(Math.sin), cos: trig(Math.cos), tan: trig(Math.tan),
    asin: Math.asin, acos: Math.acos, atan: Math.atan,
    ln: Math.log, log: Math.log10, exp: Math.exp,
    floor: Math.floor, ceil: Math.ceil, round: Math.round
};

function normalize(s) {
    // 全形 ASCII（U+FF01–FF5E）換成半形，中文輸入法打出來的「１＋２」也能算。
    s = s.replace(/[！-～]/g, c => String.fromCharCode(c.charCodeAt(0) - 0xfee0));
    return s.replace(/[×✕]/g, "*").replace(/÷/g, "/").replace(/[−–]/g, "-").replace(/\*\*/g, "^");
}

function tokenize(s) {
    const tokens = [];
    const re = /\s*(?:(\d+\.?\d*(?:e[+-]?\d+)?|\.\d+(?:e[+-]?\d+)?)|([a-zπ√]+)|([-+*/%^()!]))/iy;
    let m;
    while (re.lastIndex < s.length) {
        const start = re.lastIndex;
        if (/^\s*$/.test(s.slice(start)))
            break;
        m = re.exec(s);
        if (!m)
            return null;
        if (m[1] !== undefined)
            tokens.push({ type: "num", value: parseFloat(m[1]) });
        else if (m[2] !== undefined)
            tokens.push({ type: "name", value: m[2].toLowerCase() });
        else
            tokens.push({ type: "op", value: m[3] });
    }
    return tokens;
}

function factorial(n) {
    if (n < 0 || !Number.isInteger(n) || n > 170)
        throw new Error("factorial");
    let r = 1;
    for (let i = 2; i <= n; i++)
        r *= i;
    return r;
}

// 回傳 { value, ops }：ops 是實際做了幾次運算（二元運算、隱含乘法、次方、函式、階乘），
// 只有正負號或括號的（「-5」「(5)」）是 0。
function parse(tokens) {
    let pos = 0;
    let ops = 0;
    const peek = () => tokens[pos];
    const isOp = (v) => peek() && peek().type === "op" && peek().value === v;
    const fail = () => { throw new Error("syntax"); };

    // expr := term (('+'|'-') term)*
    function expr() {
        let v = term();
        while (isOp("+") || isOp("-")) {
            const op = tokens[pos++].value;
            const r = term();
            ops++;
            v = op === "+" ? v + r : v - r;
        }
        return v;
    }
    // term := unary (('*'|'/'|'%') unary | 隱含乘法 power)*
    function term() {
        let v = unary();
        for (;;) {
            if (isOp("*") || isOp("/") || isOp("%")) {
                const op = tokens[pos++].value;
                const r = unary();
                ops++;
                v = op === "*" ? v * r : op === "/" ? v / r : v % r;
            } else if (peek() && (peek().type === "num" || peek().type === "name" || isOp("("))) {
                v *= power();
                ops++;
            } else {
                return v;
            }
        }
    }
    // unary := ('-'|'+') unary | power；-2^2 = -4，跟一般計算機相同。
    function unary() {
        if (isOp("-")) {
            pos++;
            return -unary();
        }
        if (isOp("+")) {
            pos++;
            return unary();
        }
        return power();
    }
    // power := postfix ('^' unary)?，右結合。
    function power() {
        const base = postfix();
        if (isOp("^")) {
            pos++;
            ops++;
            return Math.pow(base, unary());
        }
        return base;
    }
    function postfix() {
        let v = primary();
        while (isOp("!")) {
            pos++;
            ops++;
            v = factorial(v);
        }
        return v;
    }
    function primary() {
        const t = peek();
        if (!t)
            fail();
        if (t.type === "num") {
            pos++;
            return t.value;
        }
        if (isOp("(")) {
            pos++;
            const v = expr();
            if (!isOp(")"))
                fail();
            pos++;
            return v;
        }
        if (t.type === "name") {
            pos++;
            if (t.value in constants)
                return constants[t.value];
            if (t.value in functions) {
                ops++;
                return functions[t.value](power());
            }
        }
        fail();
    }

    const value = expr();
    if (pos !== tokens.length)
        fail();
    return { value, ops };
}

// 算得出來就回傳結果字串，否則回傳 ""。
// 只有一個數字或常數（「42」、「e」，加上正負號或括號也一樣）不算算式，不然搜尋「e」就會冒出 2.718…。
function evaluate(text) {
    const s = normalize(text.trim());
    if (s === "")
        return "";
    const tokens = tokenize(s);
    if (!tokens || tokens.length < 2)
        return "";
    // 要有運算子、函式，或數字接常數（2pi），像「1 2」這種只是數字並排的不算。
    const has = f => tokens.some(f);
    if (!has(t => t.type === "op" || (t.type === "name" && t.value in functions))
        && !(has(t => t.type === "num") && has(t => t.type === "name")))
        return "";
    let v;
    try {
        const r = parse(tokens);
        if (r.ops === 0)
            return "";
        v = r.value;
    } catch (e) {
        return "";
    }
    if (typeof v !== "number" || Number.isNaN(v))
        return "";
    if (!Number.isFinite(v))
        return v > 0 ? "∞" : "-∞";
    return format(v);
}

// 12 位有效數字，去掉浮點誤差（0.1+0.2 → 0.3）與多餘的 0。
function format(v) {
    if (v === 0)
        return "0";
    const abs = Math.abs(v);
    if (abs >= 1e15 || abs < 1e-9)
        return v.toPrecision(12).replace(/\.?0+e/, "e");
    return String(parseFloat(v.toPrecision(12)));
}
