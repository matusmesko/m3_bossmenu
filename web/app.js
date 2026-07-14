const App = document.getElementById('app');
const Content = document.getElementById('content');

const RESOURCE = (window.GetParentResourceName && GetParentResourceName()) || 'm3_bossmenu';

async function nui(event, data) {
    try {
        const r = await fetch(`https://${RESOURCE}/${event}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(data ?? {}),
        });
        return await r.json();
    } catch (e) {
        return null;
    }
}

function esc(v) {
    return String(v ?? '').replace(/[&<>"']/g, c => ({
        '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
    }[c]));
}

function money(n) {
    return '$' + Number(n || 0).toLocaleString('en-US');
}

function loader() {
    Content.innerHTML = '<div class="loader-wrap"><div class="loader"></div></div>';
}



const THEME_KEY = 'm3bm_theme';
function applyTheme(t) {
    document.documentElement.dataset.theme = t;
    const btn = document.getElementById('themeBtn');
    if (btn) btn.innerHTML = t === 'dark'
        ? '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="5"/><line x1="12" y1="1" x2="12" y2="3"/><line x1="12" y1="21" x2="12" y2="23"/><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/><line x1="1" y1="12" x2="3" y2="12"/><line x1="21" y1="12" x2="23" y2="12"/><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/></svg> Light mode'
        : '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg> Dark mode';
}
document.getElementById('themeBtn').onclick = () => {
    const next = document.documentElement.dataset.theme === 'dark' ? 'light' : 'dark';
    localStorage.setItem(THEME_KEY, next);
    applyTheme(next);
};
applyTheme(localStorage.getItem(THEME_KEY) || 'dark');


function modal(title, bodyHtml, onConfirm, confirmLabel, confirmClass) {
    const wrap = document.createElement('div');
    wrap.style.cssText = 'position:absolute;inset:0;background:rgba(0,0,0,.35);backdrop-filter:blur(4px);display:grid;place-items:center;z-index:50';
    wrap.innerHTML = `
        <div class="card" style="width:400px;margin:0;border-radius:20px;box-shadow:0 20px 60px rgba(0,0,0,.3);animation:popIn .22s ease both">
            <h3 style="margin-bottom:12px">${esc(title)}</h3>
            <div style="font-size:14px;color:var(--text-2);margin-bottom:16px">${bodyHtml}</div>
            <div style="display:flex;gap:10px;justify-content:flex-end">
                <button class="btn btn-ghost" data-cancel>Cancel</button>
                <button class="btn ${confirmClass || 'btn-blue'}" data-ok>${esc(confirmLabel || 'Confirm')}</button>
            </div>
        </div>`;
    document.querySelector('.tablet').appendChild(wrap);
    wrap.querySelector('[data-cancel]').onclick = () => wrap.remove();
    wrap.querySelector('[data-ok]').onclick = () => { wrap.remove(); onConfirm(); };
}


const DD_CHEV = '<svg viewBox="0 0 24 24" width="13" height="13" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 12 15 18 9"/></svg>';

function dd(attrs, options, selected) {
    const sel = options.find(o => String(o.value) === String(selected)) ?? options[0];
    return `
    <div class="dd" ${attrs} data-value="${esc(sel?.value ?? '')}">
        <button class="dd-btn" type="button"><span>${esc(sel?.label ?? '—')}</span>${DD_CHEV}</button>
        <div class="dd-menu">
            ${options.map(o => `<div class="dd-item${String(o.value) === String(sel?.value) ? ' sel' : ''}" data-v="${esc(o.value)}">${esc(o.label)}</div>`).join('')}
        </div>
    </div>`;
}

function closeAllDd(except) {
    document.querySelectorAll('.dd.open').forEach(d => { if (d !== except) d.classList.remove('open'); });
}
document.addEventListener('click', () => closeAllDd());

function bindDropdowns(onChange) {
    Content.querySelectorAll('.dd').forEach(d => {
        const btn = d.querySelector('.dd-btn');
        btn.onclick = (e) => {
            e.stopPropagation();
            closeAllDd(d);
            const menu = d.querySelector('.dd-menu');
            const rect = btn.getBoundingClientRect();
            const spaceBelow = window.innerHeight - rect.bottom;
            menu.classList.toggle('up', spaceBelow < 240 && rect.top > 260);
            d.classList.toggle('open');
        };
        d.querySelectorAll('.dd-item').forEach(it => {
            it.onclick = async (e) => {
                e.stopPropagation();
                d.classList.remove('open');
                if (it.dataset.v === d.dataset.value) return;
                d.dataset.value = it.dataset.v;
                btn.querySelector('span').textContent = it.textContent;
                d.querySelectorAll('.dd-item').forEach(x => x.classList.toggle('sel', x === it));
                onChange(d, it.dataset.v);
            };
        });
    });
}


const PALETTE = ['#0a84ff', '#30d158', '#ff9f0a', '#bf5af2', '#ff375f', '#64d2ff', '#ffd60a', '#98989d'];

function shortNum(n) {
    n = +n || 0;
    if (n >= 1000000) return (n / 1000000).toFixed(1).replace(/\.0$/, '') + 'M';
    if (n >= 1000) return (n / 1000).toFixed(1).replace(/\.0$/, '') + 'k';
    return String(n);
}

function barChart(data) {
    const width = 460, height = 180;
    const pad = { l: 8, r: 8, t: 22, b: 26 };
    const W = width - pad.l - pad.r;
    const H = height - pad.t - pad.b;
    const max = Math.max(...data.map(x => +x.total || 0), 1);
    const step = W / data.length;
    const bw = Math.min(36, step * 0.58);
    let out = '';
    data.forEach((x, i) => {
        const v = +x.total || 0;
        const h = Math.max(4, (v / max) * H);
        const bx = pad.l + i * step + (step - bw) / 2;
        const by = pad.t + H - h;
        out += `<rect x="${bx}" y="${by}" width="${bw}" height="${h}" rx="6"
                    fill="${v > 0 ? 'var(--accent)' : 'rgba(120,120,128,0.22)'}" opacity="${v > 0 ? 1 : 0.9}">
                    <title>${esc(x.d)} — ${money(v)}</title></rect>`;
        if (v > 0) out += `<text x="${bx + bw / 2}" y="${by - 7}" text-anchor="middle" font-size="10" font-weight="600" fill="var(--muted)">${shortNum(v)}</text>`;
        out += `<text x="${bx + bw / 2}" y="${height - 8}" text-anchor="middle" font-size="10" fill="var(--muted)">${esc(x.d)}</text>`;
    });
    return `<svg viewBox="0 0 ${width} ${height}" style="width:100%;height:auto;display:block">${out}</svg>`;
}

function donutChart(items) {
    const total = items.reduce((s, i) => s + (+i.cnt || 0), 0);
    const R = 40, C = 2 * Math.PI * R;
    let off = 0, segs = '';
    items.forEach((it, i) => {
        const frac = total ? (+it.cnt || 0) / total : 0;
        if (frac > 0) {
            segs += `<circle r="${R}" cx="60" cy="60" fill="none" stroke="${PALETTE[i % PALETTE.length]}"
                stroke-width="15" stroke-linecap="butt"
                stroke-dasharray="${(frac * C).toFixed(2)} ${C.toFixed(2)}"
                stroke-dashoffset="${(-off * C).toFixed(2)}" transform="rotate(-90 60 60)">
                <title>${esc(it.label)}: ${it.cnt}</title></circle>`;
            off += frac;
        }
    });
    const legend = items.map((it, i) => `
        <div style="display:flex;align-items:center;gap:9px;font-size:13px;margin:5px 0">
            <span style="width:10px;height:10px;border-radius:3px;background:${PALETTE[i % PALETTE.length]};flex-shrink:0"></span>
            <span style="flex:1;color:var(--text-2);overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${esc(it.label)}</span>
            <b>${it.cnt}</b>
        </div>`).join('');
    return `
    <div style="display:flex;align-items:center;gap:22px">
        <svg viewBox="0 0 120 120" style="width:128px;flex-shrink:0">
            ${segs || `<circle r="${R}" cx="60" cy="60" fill="none" stroke="rgba(120,120,128,0.18)" stroke-width="15"/>`}
            <text x="60" y="58" text-anchor="middle" font-size="21" font-weight="700" fill="var(--text)">${total}</text>
            <text x="60" y="75" text-anchor="middle" font-size="8.5" letter-spacing="0.6" fill="var(--muted)">EMPLOYEES</text>
        </svg>
        <div style="flex:1;min-width:0">${legend || '<div class="muted" style="font-size:13px">No positions</div>'}</div>
    </div>`;
}


let currentPage = 'dashboard';

const ICONS = {
    bank: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="3" y1="22" x2="21" y2="22"/><line x1="6" y1="18" x2="6" y2="11"/><line x1="10" y1="18" x2="10" y2="11"/><line x1="14" y1="18" x2="14" y2="11"/><line x1="18" y1="18" x2="18" y2="11"/><polygon points="12 2 20 7 4 7"/></svg>',
    wallet: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="6" width="20" height="14" rx="2"/><path d="M16 13h4"/><path d="M2 10h20"/></svg>',
};

async function renderDashboard() {
    currentPage = 'dashboard';
    loader();
    const d = await nui('overview');
    if (!d) { Content.innerHTML = '<div class="empty">Failed to load data</div>'; return; }

    document.getElementById('companyName').textContent = d.label || d.group;
    document.getElementById('bossName').textContent = d.bossName || '—';
    document.getElementById('bossGrade').textContent = d.gradeLabel || 'Management';

    Content.innerHTML = `
        <div class="page-head"><div class="page-title">Dashboard</div></div>

        <div class="card hero">
            <div class="hero-left">
                <div class="hero-logo">
                    <svg viewBox="0 0 24 24" width="30" height="30" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="7" width="20" height="14" rx="2"/><path d="M16 21V5a2 2 0 0 0-2-2h-4a2 2 0 0 0-2 2v16"/></svg>
                </div>
                <div>
                    <div class="hero-name">${esc(d.label || d.group)}</div>
                    <div class="hero-sub">Administrative overview</div>
                </div>
            </div>
            <div class="hero-right">
                <div class="hero-count">${d.activeNow} <small>/ ${d.employees}</small></div>
                <div class="hero-active">● ON DUTY RIGHT NOW</div>
            </div>
        </div>

        <div class="stats">
            <div class="stat"><div class="stat-num">${money(d.balance ?? 0)}</div><div class="stat-label">Account balance</div></div>
            <div class="stat"><div class="stat-num">${d.employees}</div><div class="stat-label">Employees</div></div>
            <div class="stat"><div class="stat-num">${d.vehOut} <small>/ ${d.vehTotal}</small></div><div class="stat-label">Vehicles out</div></div>
            <div class="stat"><div class="stat-num">${d.unpaidCount} <small>(${money(d.unpaidSum)})</small></div><div class="stat-label">Unpaid invoices</div></div>
        </div>

        <div class="dash-grid" style="margin-bottom:18px">
            <div class="card">
                <h3>Income</h3>
                <div class="card-sub" style="margin-bottom:14px">Paid invoices — last 7 days</div>
                ${barChart(d.income7 || [])}
            </div>
            <div class="card">
                <h3>Team structure</h3>
                <div class="card-sub" style="margin-bottom:14px">Employees per position</div>
                ${donutChart(d.gradeDist || [])}
            </div>
        </div>

        <div class="dash-grid">
            <div class="card">
                <h3>Hire an employee</h3>
                <div class="card-sub" style="margin-bottom:14px">The menu closes and you pick a person nearby. They start at the lowest position.</div>
                <button class="btn btn-blue" id="hireBtn" style="width:100%">
                    Hire a nearby person
                </button>
            </div>

            <div class="card" style="margin-top: -50px">
                <h3>Announcement</h3>
                <div class="card-sub" style="margin-bottom:12px">Sends a notification to every employee currently on duty.</div>
                <textarea class="textarea" id="announceText" maxlength="200" placeholder="Message for the team…"></textarea>
                <div style="display:flex;justify-content:flex-end;margin-top:10px">
                    <button class="btn btn-ghost" id="announceBtn">Send announcement</button>
                </div>
            </div>
        </div>`;

    document.getElementById('hireBtn').onclick = () => nui('hire');

    document.getElementById('announceBtn').onclick = async () => {
        const el = document.getElementById('announceText');
        const msg = el.value.trim();
        if (!msg) return;
        const btn = document.getElementById('announceBtn');
        btn.disabled = true;
        await nui('announce', msg);
        el.value = '';
        btn.disabled = false;
        btn.textContent = 'Sent ✓';
        setTimeout(() => { btn.textContent = 'Send announcement'; }, 1600);
    };
}

async function renderSettings() {
    currentPage = 'settings';
    loader();
    const [d, pr] = await Promise.all([nui('settings'), nui('payroll')]);
    if (!d) { Content.innerHTML = '<div class="empty">Failed to load data</div>'; return; }

    const roleOpts = ['none', ...(d.accountRoles || [])].map(r =>
        ({ value: r, label: r === 'none' ? '— no access —' : r }));

    const payModeOpts = [
        { value: 'off', label: 'Disabled' },
        { value: 'auto', label: 'Automatic' },
    ];

    Content.innerHTML = `
        <div class="page-head"><div class="page-title">Company settings</div></div>

        <div class="card">
            <h3>Company profile</h3>
            <div class="card-sub" style="margin-bottom:14px">Display name and bank account</div>

            <div style="display:flex;gap:10px;margin-bottom:16px">
                <input class="input" id="companyLabel" maxlength="60" value="${esc(d.label || '')}" placeholder="Company name" />
                <button class="btn btn-blue" id="saveLabelBtn" style="flex-shrink:0">Save</button>
            </div>

            <div class="acc-row">
                <span class="acc-k">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 7h-9m9 5h-9m9 5h-9M5 7h.01M5 12h.01M5 17h.01"/></svg>
                    Group ID
                </span>
                <span class="acc-v mono">${esc(d.group)}</span>
            </div>
            <div class="acc-row">
                <span class="acc-k">${ICONS.bank} Bank account number</span>
                <span style="display:flex;align-items:center;gap:8px">
                    <input class="input mono" id="accountNumber" style="width:170px" value="${d.accountId ? esc(d.accountId) : ''}" placeholder="Account number" />
                    <button class="btn btn-ghost btn-sm" id="saveAccountBtn" style="flex-shrink:0">Save</button>
                </span>
            </div>
            <div class="acc-row">
                <span class="acc-k">${ICONS.wallet} Balance</span>
                <span class="acc-v">${money(d.balance ?? 0)}</span>
            </div>
            ${(d.accounts || []).length > 1 ? `
                <div class="card-sub" style="margin-top:12px">Company accounts</div>
                ${d.accounts.map(a => `
                    <div class="acc-row" style="padding:8px 4px">
                        <span class="mono muted">${esc(a.id)}${a.label ? ` <span style="font-family:inherit">· ${esc(a.label)}</span>` : ''}</span>
                        <span style="display:flex;align-items:center;gap:10px">
                            <span class="acc-v">${money(a.balance ?? 0)}</span>
                            ${a.isDefault == 1 ? '<span class="badge green">Active</span>' : ''}
                        </span>
                    </div>`).join('')}
            ` : ''}
            <div id="accError" style="margin-top:8px;font-size:13px;color:var(--red)"></div>
        </div>

        <div class="card">
            <h3>Positions &amp; account access</h3>
            <div class="card-sub" style="margin-bottom:10px">Rename positions and choose which rank can use the company account</div>
            ${(d.grades || []).map(g => `
                <div class="grade-access-row">
                    <span class="muted mono" style="width:26px;flex-shrink:0">${g.grade}</span>
                    <input class="input" data-gradelabel="${g.grade}" maxlength="40" value="${esc(g.label || '')}" style="flex:1" />
                    <button class="btn btn-ghost btn-sm" data-gradesave="${g.grade}" style="flex-shrink:0">Save</button>
                    ${dd(`data-rolegrade="${g.grade}"`, roleOpts, g.accountRole || 'none')}
                </div>`).join('')}
        </div>

        ${pr ? `
        <div class="card">
            <h3>Payroll</h3>
            <div class="card-sub" style="margin-bottom:12px">Salaries are paid from the company account to employees who are on duty.</div>

            <div style="display:flex;align-items:center;gap:12px;flex-wrap:wrap;margin-bottom:14px">
                ${dd('data-paymode', payModeOpts, pr.enabled ? 'auto' : 'off')}
                <span style="display:inline-flex;align-items:center;gap:8px">
                    <span class="muted" style="font-size:13px">every</span>
                    <input class="input mono" id="payInterval" type="number" min="5" max="1440" style="width:86px" value="${pr.intervalMin || 60}" />
                    <span class="muted" style="font-size:13px">minutes</span>
                </span>
                <button class="btn btn-ghost btn-sm" id="savePayrollBtn">Save</button>
                <span style="flex:1"></span>
                <button class="btn btn-blue" id="payNowBtn">Pay out now</button>
            </div>

            <div class="card-sub" style="margin-bottom:6px">Salary per position (0 = no salary)</div>
            ${(pr.grades || []).map(g => `
                <div class="grade-access-row">
                    <span style="flex:1">${esc(g.label || ('Grade ' + g.grade))}</span>
                    <span style="display:inline-flex;align-items:center;gap:8px">
                        <span class="muted">$</span>
                        <input class="input mono" data-salary="${g.grade}" type="number" min="0" style="width:110px"
                            value="${(pr.salaries && pr.salaries[g.grade]) || 0}" />
                        <button class="btn btn-ghost btn-sm" data-salarysave="${g.grade}">Save</button>
                    </span>
                </div>`).join('')}
            <div id="payMsg" class="muted" style="margin-top:10px;font-size:13px"></div>
        </div>` : ''}`;

    if (pr) {
        document.getElementById('savePayrollBtn').onclick = async () => {
            const btn = document.getElementById('savePayrollBtn');
            btn.disabled = true;
            await nui('setPayroll', {
                enabled: Content.querySelector('[data-paymode]').dataset.value === 'auto',
                intervalMin: +document.getElementById('payInterval').value || 60,
            });
            btn.disabled = false;
            btn.textContent = '✓';
            setTimeout(() => { btn.textContent = 'Save'; }, 1400);
        };

        document.getElementById('payNowBtn').onclick = () => modal('Pay out salaries',
            'Pays the configured salary to every employee currently on duty, from the company account. Continue?',
            async () => {
                const res = await nui('payNow');
                const msgEl = document.getElementById('payMsg');
                if (msgEl) msgEl.textContent = (res && res.err) || 'Done.';
            }, 'Pay out');

        Content.querySelectorAll('[data-salarysave]').forEach(btn => {
            btn.onclick = async () => {
                const grade = +btn.dataset.salarysave;
                const input = Content.querySelector(`[data-salary="${grade}"]`);
                btn.disabled = true;
                await nui('setSalary', { grade: grade, amount: +input.value || 0 });
                btn.disabled = false;
                btn.textContent = '✓';
                setTimeout(() => { btn.textContent = 'Save'; }, 1400);
            };
        });
    }

    document.getElementById('saveAccountBtn').onclick = async () => {
        const errEl = document.getElementById('accError');
        errEl.textContent = '';
        const val = document.getElementById('accountNumber').value.trim();
        if (!val) return;
        const btn = document.getElementById('saveAccountBtn');
        btn.disabled = true;
        const res = await nui('setAccountNumber', { accountId: val });
        btn.disabled = false;
        if (res && res.ok === true) {
            renderSettings();
        } else {
            errEl.textContent = (res && res.err) || 'Failed to switch the account.';
        }
    };

    document.getElementById('saveLabelBtn').onclick = async () => {
        const val = document.getElementById('companyLabel').value.trim();
        if (!val) return;
        const btn = document.getElementById('saveLabelBtn');
        btn.disabled = true;
        await nui('renameCompany', val);
        document.getElementById('companyName').textContent = val;
        btn.disabled = false;
        btn.textContent = '✓';
        setTimeout(() => { btn.textContent = 'Save'; }, 1400);
    };

    Content.querySelectorAll('[data-gradesave]').forEach(btn => {
        btn.onclick = async () => {
            const grade = +btn.dataset.gradesave;
            const input = Content.querySelector(`[data-gradelabel="${grade}"]`);
            const val = input.value.trim();
            if (!val) return;
            btn.disabled = true;
            await nui('renameGrade', { grade: grade, label: val });
            btn.disabled = false;
            btn.textContent = '✓';
            setTimeout(() => { btn.textContent = 'Save'; }, 1400);
        };
    });

    bindDropdowns(async (el, value) => {
        if (el.dataset.rolegrade !== undefined) {
            await nui('setAccountRole', { grade: +el.dataset.rolegrade, role: value });
        }
    });
}

async function renderEmployees() {
    currentPage = 'employees';
    loader();
    const d = await nui('employees');
    if (!d || !d.list) { Content.innerHTML = '<div class="empty">Failed to load data</div>'; return; }

    const gradeOpts = (d.grades || []).map(g =>
        ({ value: g.grade, label: g.label || ('Grade ' + g.grade) }));

    const draw = (filter) => {
        const rows = d.list.filter(e => !filter || e.fullName.toLowerCase().includes(filter));
        document.getElementById('empBody').innerHTML = rows.length ? rows.map(e => `
            <tr>
                <td>
                    <b>${esc(e.fullName)}</b>
                    ${e.isSelf ? '<span class="badge muted-badge" style="margin-left:8px">You</span>' : ''}
                </td>
                <td>${e.onDuty
                    ? '<span class="badge green">On duty</span>'
                    : e.online
                        ? '<span class="badge amber">Online</span>'
                        : '<span class="badge muted-badge">Offline</span>'}</td>
                <td>
                    ${e.editable
                        ? dd(`data-empgrade="${e.charId}"`, gradeOpts, e.grade)
                        : `<span>${esc(e.gradeLabel || ('Grade ' + e.grade))}</span>`}
                </td>
                <td>
                    <span style="display:inline-flex;align-items:center;gap:6px">
                        <input class="input mono" data-empacc="${e.charId}" style="width:120px;padding:7px 10px;font-size:13px"
                            value="${e.payoutAccount ? esc(e.payoutAccount) : ''}" placeholder="Default" />
                        <button class="btn btn-ghost btn-sm" data-empaccsave="${e.charId}">✓</button>
                    </span>
                </td>
                <td style="text-align:right">
                    ${e.editable ? `<button class="btn btn-red btn-sm" data-fire="${e.charId}" data-name="${esc(e.fullName)}">Fire</button>` : ''}
                </td>
            </tr>`).join('') : '<tr><td colspan="5" class="empty">No employees</td></tr>';

        bindDropdowns(async (el, value) => {
            if (el.dataset.empgrade !== undefined) {
                const res = await nui('setGrade', { charId: +el.dataset.empgrade, grade: +value });
                if (res !== true && !(Array.isArray(res) && res[0] === true)) renderEmployees();
            }
        });
        Content.querySelectorAll('[data-empaccsave]').forEach(btn => {
            btn.onclick = async () => {
                const charId = +btn.dataset.empaccsave;
                const input = Content.querySelector(`[data-empacc="${charId}"]`);
                btn.disabled = true;
                const res = await nui('setEmployeeAccount', { charId: charId, accountId: input.value.trim() });
                btn.disabled = false;
                if (res && res.ok === true) {
                    btn.textContent = '✓';
                    input.style.boxShadow = '0 0 0 3px rgba(52,199,89,0.35)';
                    setTimeout(() => { input.style.boxShadow = ''; }, 1200);
                } else {
                    input.style.boxShadow = '0 0 0 3px rgba(255,59,48,0.4)';
                    input.title = (res && res.err) || 'Error';
                    setTimeout(() => { input.style.boxShadow = ''; }, 1600);
                }
            };
        });
        Content.querySelectorAll('[data-fire]').forEach(btn => {
            btn.onclick = () => modal('Fire employee',
                `Do you really want to fire <b>${btn.dataset.name}</b>? This cannot be undone.`,
                async () => {
                    await nui('fire', { charId: +btn.dataset.fire });
                    renderEmployees();
                }, 'Fire', 'btn-red');
        });
    };

    Content.innerHTML = `
        <div class="page-head">
            <div class="page-title">Employees <span class="muted" style="font-size:16px;font-weight:500">(${d.list.length})</span></div>
            <input class="search" id="empSearch" placeholder="Search employee…" />
        </div>
        <div class="card" style="padding:0">
            <table>
                <thead><tr><th>Name</th><th>Status</th><th>Position</th><th>Payout account</th><th style="text-align:right">Action</th></tr></thead>
                <tbody id="empBody"></tbody>
            </table>
        </div>`;

    draw('');
    const s = document.getElementById('empSearch');
    s.addEventListener('input', () => draw(s.value.trim().toLowerCase()));
}

async function renderVehicles() {
    currentPage = 'vehicles';
    loader();
    const d = await nui('vehicles');
    if (!d || !d.list) { Content.innerHTML = '<div class="empty">Failed to load data</div>'; return; }

    const gradeOpts = [{ value: 0, label: 'Everyone' }, ...(d.grades || []).map(g =>
        ({ value: g.grade, label: (g.label || ('Grade ' + g.grade)) + '+' }))];

    const draw = (filter) => {
        const rows = d.list.filter(v => !filter
            || (v.modelName || '').toLowerCase().includes(filter)
            || (v.plate || '').toLowerCase().includes(filter));
        document.getElementById('vehBody').innerHTML = rows.length ? rows.map(v => `
            <tr>
                <td><b>${esc(v.modelName || v.model)}</b><span class="plate-chip">${esc(v.plate)}</span></td>
                <td style="text-align:right">${dd(`data-vehgrade="${v.id}"`, gradeOpts, v.use_grade || 0)}</td>
            </tr>`).join('') : '<tr><td colspan="2" class="empty">No vehicles</td></tr>';

        bindDropdowns(async (el, value) => {
            if (el.dataset.vehgrade !== undefined) {
                await nui('setVehicleGrade', { id: +el.dataset.vehgrade, grade: +value });
            }
        });
    };

    Content.innerHTML = `
        <div class="page-head">
            <div class="page-title">Vehicles <span class="muted" style="font-size:16px;font-weight:500">(${d.list.length})</span></div>
            <input class="search" id="vehSearch" placeholder="Search (model, plate)…" />
        </div>
        <div class="card" style="padding:0">
            <table>
                <thead><tr><th>Vehicle</th><th style="text-align:right">Min. rank</th></tr></thead>
                <tbody id="vehBody"></tbody>
            </table>
        </div>`;

    draw('');
    const s = document.getElementById('vehSearch');
    s.addEventListener('input', () => draw(s.value.trim().toLowerCase()));
}

async function renderInvoices() {
    currentPage = 'invoices';
    loader();
    const d = await nui('invoices');
    if (!d || !d.list) { Content.innerHTML = '<div class="empty">Failed to load data</div>'; return; }

    let filter = 'all';

    const statusCell = (i) => {
        if (i.paid == 1) return `<span class="badge green">Paid</span> <span class="muted" style="font-size:12px;margin-left:6px">${esc(i.paidAtF || '')}</span>`;
        if (i.overdue == 1) return '<span class="badge red">Overdue</span>';
        return '<span class="badge amber">Unpaid</span>';
    };

    const draw = () => {
        const rows = d.list.filter(i =>
            filter === 'all' ? true : filter === 'paid' ? i.paid == 1 : i.paid != 1);
        document.getElementById('invBody').innerHTML = rows.length ? rows.map(i => `
            <tr>
                <td class="mono muted">#${i.id}</td>
                <td><b>${esc(i.toName || 'Unknown')}</b></td>
                <td><b>${money(i.amount)}</b></td>
                <td class="muted" style="max-width:260px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap" title="${esc(i.message || '')}">${esc(i.message || '—')}</td>
                <td class="mono">${esc(i.sentAt || '—')}</td>
                <td class="mono">${esc(i.dueDate || '—')}</td>
                <td>${statusCell(i)}</td>
            </tr>`).join('') : '<tr><td colspan="7" class="empty">No invoices</td></tr>';
    };

    const unpaid = d.list.filter(i => i.paid != 1).length;

    Content.innerHTML = `
        <div class="page-head">
            <div class="page-title">Invoices</div>
        </div>
        <div class="tabs">
            <button class="tab active" data-f="all">All (${d.list.length})</button>
            <button class="tab" data-f="unpaid">Unpaid (${unpaid})</button>
            <button class="tab" data-f="paid">Paid (${d.list.length - unpaid})</button>
        </div>
        <div class="card" style="padding:0">
            <table>
                <thead><tr><th>#</th><th>Recipient</th><th>Amount</th><th>Note</th><th>Issued</th><th>Due</th><th>Status</th></tr></thead>
                <tbody id="invBody"></tbody>
            </table>
        </div>`;

    Content.querySelectorAll('.tab').forEach(t => t.onclick = () => {
        Content.querySelectorAll('.tab').forEach(x => x.classList.toggle('active', x === t));
        filter = t.dataset.f;
        draw();
    });
    draw();
}


async function renderAdmin() {
    currentPage = 'admin';
    loader();
    const r = await nui('admin_groups');
    const d = r && r.ok;
    if (!d) { Content.innerHTML = '<div class="empty">No permission</div>'; return; }

    const roleOpts = ['none', ...(d.accountRoles || [])].map(x =>
        ({ value: x, label: x === 'none' ? '— no access —' : x }));

    let rowId = 0;
    const gradeRowHtml = (label, role) => {
        rowId++;
        return `
        <div class="grade-access-row" data-graderow="${rowId}">
            <span class="muted mono grade-num" style="width:26px;flex-shrink:0"></span>
            <input class="input" data-glabel maxlength="40" value="${esc(label || '')}" placeholder="Position name" style="flex:1" />
            ${dd('data-grole', roleOpts, role || 'none')}
            <button class="btn btn-red btn-sm" data-gdel style="flex-shrink:0">✕</button>
        </div>`;
    };

    Content.innerHTML = `
        <div class="page-head"><div class="page-title">Group manager</div></div>

        <div class="card">
            <h3>Create a new group</h3>
            <div class="card-sub" style="margin-bottom:14px">Row 1 is the lowest position, the last row is the boss.</div>

            <div style="display:flex;gap:10px;margin-bottom:14px">
                <input class="input" id="ngName" maxlength="30" placeholder="Group id (e.g. mechanic)" style="flex:1" />
                <input class="input" id="ngLabel" maxlength="60" placeholder="Display name (e.g. Los Santos Customs)" style="flex:2" />
            </div>

            <div id="gradeRows">
                ${gradeRowHtml('Employee', 'none')}
                ${gradeRowHtml('Boss', 'manager')}
            </div>

            <div style="display:flex;justify-content:space-between;align-items:center;margin-top:12px">
                <button class="btn btn-ghost btn-sm" id="addGradeBtn">+ Add position</button>
                <button class="btn btn-blue" id="createGroupBtn">Create group</button>
            </div>
            <div id="ngError" class="muted" style="margin-top:10px;font-size:13px;color:var(--red)"></div>
        </div>

        <div class="card" style="padding:0">
            <table>
                <thead><tr><th>Group</th><th>ID</th><th>Positions</th><th>Members</th><th style="text-align:right">Action</th></tr></thead>
                <tbody>
                ${(d.list || []).length ? d.list.map(g => `
                    <tr>
                        <td><b>${esc(g.label || g.name)}</b></td>
                        <td class="mono muted">${esc(g.name)}</td>
                        <td>${g.gradeCount}</td>
                        <td>${g.memberCount}</td>
                        <td style="text-align:right">
                            <button class="btn btn-ghost btn-sm" data-editgroup="${esc(g.name)}">Edit</button>
                            <button class="btn btn-red btn-sm" data-delgroup="${esc(g.name)}" data-label="${esc(g.label || g.name)}" style="margin-left:6px">Delete</button>
                        </td>
                    </tr>`).join('') : '<tr><td colspan="5" class="empty">No groups</td></tr>'}
                </tbody>
            </table>
        </div>`;

    const renumber = () => {
        Content.querySelectorAll('#gradeRows .grade-access-row').forEach((row, i) => {
            row.querySelector('.grade-num').textContent = i + 1;
        });
    };

    const bindRows = () => {
        renumber();
        bindDropdowns(() => {});
        Content.querySelectorAll('[data-gdel]').forEach(btn => {
            btn.onclick = () => {
                if (Content.querySelectorAll('#gradeRows .grade-access-row').length <= 1) return;
                btn.closest('.grade-access-row').remove();
                renumber();
            };
        });
    };
    bindRows();

    document.getElementById('addGradeBtn').onclick = () => {
        if (Content.querySelectorAll('#gradeRows .grade-access-row').length >= 20) return;
        document.getElementById('gradeRows').insertAdjacentHTML('beforeend', gradeRowHtml('', 'none'));
        bindRows();
    };

    document.getElementById('createGroupBtn').onclick = async () => {
        const errEl = document.getElementById('ngError');
        errEl.textContent = '';

        const grades = [...Content.querySelectorAll('#gradeRows .grade-access-row')].map(row => ({
            label: row.querySelector('[data-glabel]').value.trim(),
            accountRole: row.querySelector('.dd').dataset.value,
        }));

        const payload = {
            name: document.getElementById('ngName').value.trim(),
            label: document.getElementById('ngLabel').value.trim(),
            grades: grades,
        };

        const btn = document.getElementById('createGroupBtn');
        btn.disabled = true;
        const res = await nui('admin_createGroup', payload);
        btn.disabled = false;

        if (res && res.ok === true) {
            renderAdmin();
        } else {
            errEl.textContent = (res && res.err) || 'Failed to create the group.';
        }
    };

    Content.querySelectorAll('[data-delgroup]').forEach(btn => {
        btn.onclick = () => modal('Delete group',
            `Do you really want to delete <b>${btn.dataset.label}</b>? All its members will be removed from it. This cannot be undone.`,
            async () => {
                await nui('admin_deleteGroup', { name: btn.dataset.delgroup });
                renderAdmin();
            }, 'Delete', 'btn-red');
    });

    Content.querySelectorAll('[data-editgroup]').forEach(btn => {
        btn.onclick = () => renderAdminEdit(btn.dataset.editgroup);
    });
}

async function renderAdminEdit(name) {
    currentPage = 'admin';
    loader();
    const r = await nui('admin_groupDetail', { name: name });
    const g = r && r.ok;
    if (!g) { Content.innerHTML = '<div class="empty">Group not found</div>'; return; }

    const roleOpts = ['none', ...(g.accountRoles || [])].map(x =>
        ({ value: x, label: x === 'none' ? '— no access —' : x }));
    const gradeOpts = (g.grades || []).map(x =>
        ({ value: x.grade, label: x.label || ('Grade ' + x.grade) }));
    const maxGrade = Math.max(...(g.grades || []).map(x => x.grade), 0);
    const loc = g.location;

    Content.innerHTML = `
        <span class="back" id="backAdmin" style="color:var(--accent);cursor:pointer;margin-bottom:16px;display:inline-block;font-weight:500;font-size:14px">← Back to groups</span>
        <div class="page-head"><div class="page-title">${esc(g.label || g.name)} <span class="muted mono" style="font-size:15px;font-weight:500">${esc(g.name)}</span></div></div>

        <div class="card">
            <h3>Positions</h3>
            <div class="card-sub" style="margin-bottom:10px">Rename positions, change banking roles. Only the highest empty position can be removed.</div>
            ${(g.grades || []).map(x => `
                <div class="grade-access-row">
                    <span class="muted mono" style="width:26px;flex-shrink:0">${x.grade}</span>
                    <input class="input" data-aglabel="${x.grade}" maxlength="40" value="${esc(x.label || '')}" style="flex:1" />
                    <button class="btn btn-ghost btn-sm" data-agsave="${x.grade}">Save</button>
                    ${dd(`data-agrole="${x.grade}"`, roleOpts, x.accountRole || 'none')}
                    <span class="muted" style="font-size:12px;width:74px;text-align:right">${x.members} member${x.members == 1 ? '' : 's'}</span>
                    ${x.grade === maxGrade && (g.grades || []).length > 1 && x.members == 0
                        ? `<button class="btn btn-red btn-sm" data-agdel="${x.grade}">✕</button>`
                        : '<span style="width:34px"></span>'}
                </div>`).join('')}

            <div style="display:flex;gap:10px;align-items:center;margin-top:14px">
                <input class="input" id="newGradeLabel" maxlength="40" placeholder="New position name (added as highest)" style="flex:1" />
                <button class="btn btn-ghost" id="addGradeToGroup">+ Add</button>
            </div>
            <div id="ageError" style="margin-top:8px;font-size:13px;color:var(--red)"></div>
        </div>

        <div class="dash-grid">
            <div class="card">
                <h3>Boss menu location</h3>
                <div class="card-sub" style="margin-bottom:12px">${loc
                    ? `Current: <span class="mono">${(+loc.x).toFixed(2)}, ${(+loc.y).toFixed(2)}, ${(+loc.z).toFixed(2)}</span>`
                    : 'No location set — the group has no boss menu point.'}</div>
                <div style="display:flex;gap:8px;margin-bottom:10px">
                    <input class="input mono" id="locX" placeholder="X" style="flex:1" value="${loc ? esc(loc.x) : ''}" />
                    <input class="input mono" id="locY" placeholder="Y" style="flex:1" value="${loc ? esc(loc.y) : ''}" />
                    <input class="input mono" id="locZ" placeholder="Z" style="flex:1" value="${loc ? esc(loc.z) : ''}" />
                </div>
                <div style="display:flex;gap:10px;justify-content:flex-end">
                    <button class="btn btn-ghost" id="useMyPos">Use my position</button>
                    <button class="btn btn-blue" id="saveLoc">Save location</button>
                </div>
                <div id="locError" style="margin-top:8px;font-size:13px;color:var(--red)"></div>
            </div>

            <div class="card">
                <h3>Assign to a player</h3>
                <div class="card-sub" style="margin-bottom:12px">Adds an online player to this group by their server ID (or updates their position).</div>
                <div style="display:flex;gap:10px;align-items:center;flex-wrap:wrap">
                    <input class="input mono" id="assignId" type="number" min="1" placeholder="Server ID" style="width:110px" />
                    ${dd('data-assigngrade', gradeOpts, gradeOpts[0] ? gradeOpts[0].value : 1)}
                    <button class="btn btn-blue" id="assignBtn">Assign</button>
                </div>
                <div id="assignMsg" style="margin-top:10px;font-size:13px"></div>
            </div>
        </div>`;

    document.getElementById('backAdmin').onclick = () => renderAdmin();
    bindDropdowns(async (el, value) => {
        if (el.dataset.agrole !== undefined) {
            await nui('admin_setGradeRole', { name: name, grade: +el.dataset.agrole, role: value });
        }
    });

    Content.querySelectorAll('[data-agsave]').forEach(btn => {
        btn.onclick = async () => {
            const grade = +btn.dataset.agsave;
            const input = Content.querySelector(`[data-aglabel="${grade}"]`);
            if (!input.value.trim()) return;
            btn.disabled = true;
            await nui('admin_renameGrade', { name: name, grade: grade, label: input.value.trim() });
            btn.disabled = false;
            btn.textContent = '✓';
            setTimeout(() => { btn.textContent = 'Save'; }, 1400);
        };
    });

    Content.querySelectorAll('[data-agdel]').forEach(btn => {
        btn.onclick = async () => {
            const res = await nui('admin_deleteGrade', { name: name, grade: +btn.dataset.agdel });
            if (res && res.ok === true) renderAdminEdit(name);
            else document.getElementById('ageError').textContent = (res && res.err) || 'Failed to remove the position.';
        };
    });

    document.getElementById('addGradeToGroup').onclick = async () => {
        const input = document.getElementById('newGradeLabel');
        if (!input.value.trim()) return;
        const res = await nui('admin_addGrade', { name: name, label: input.value.trim() });
        if (res && res.ok === true) renderAdminEdit(name);
        else document.getElementById('ageError').textContent = (res && res.err) || 'Failed to add the position.';
    };

    document.getElementById('useMyPos').onclick = async () => {
        const c = await nui('myCoords');
        if (!c) return;
        document.getElementById('locX').value = c.x;
        document.getElementById('locY').value = c.y;
        document.getElementById('locZ').value = c.z;
    };

    document.getElementById('saveLoc').onclick = async () => {
        const errEl = document.getElementById('locError');
        errEl.textContent = '';
        const res = await nui('admin_setLocation', {
            name: name,
            x: document.getElementById('locX').value,
            y: document.getElementById('locY').value,
            z: document.getElementById('locZ').value,
        });
        if (res && res.ok === true) renderAdminEdit(name);
        else errEl.textContent = (res && res.err) || 'Failed to save the location.';
    };

    document.getElementById('assignBtn').onclick = async () => {
        const msgEl = document.getElementById('assignMsg');
        msgEl.style.color = '';
        msgEl.textContent = '';
        const res = await nui('admin_assignPlayer', {
            name: name,
            serverId: document.getElementById('assignId').value,
            grade: Content.querySelector('[data-assigngrade]').dataset.value,
        });
        if (res && res.ok === true) {
            msgEl.style.color = 'var(--green)';
            msgEl.textContent = 'Player assigned.';
        } else {
            msgEl.style.color = 'var(--red)';
            msgEl.textContent = (res && res.err) || 'Failed to assign the player.';
        }
    };
}

const PAGES = {
    dashboard: renderDashboard,
    employees: renderEmployees,
    vehicles: renderVehicles,
    invoices: renderInvoices,
    settings: renderSettings,
    admin: renderAdmin,
};

document.querySelectorAll('.nav-item').forEach(btn => {
    btn.onclick = () => {
        document.querySelectorAll('.nav-item').forEach(b => b.classList.toggle('active', b === btn));
        PAGES[btn.dataset.page]();
    };
});


function close() {
    App.classList.add('hidden');
    nui('close');
}

document.getElementById('closeBtn').onclick = close;
window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !App.classList.contains('hidden')) close();
});

function setMode(admin) {
    document.querySelectorAll('.nav-item').forEach(b => {
        const isAdminItem = b.classList.contains('nav-admin');
        b.classList.toggle('hidden', admin ? !isAdminItem : isAdminItem);
    });
    if (admin) {
        document.getElementById('companyName').textContent = 'Group manager';
        document.getElementById('bossName').textContent = 'Administration';
        document.getElementById('bossGrade').textContent = 'Server groups';
    }
}

window.addEventListener('message', (e) => {
    const msg = e.data || {};
    if (msg.action === 'open') {
        App.classList.remove('hidden');
        setMode(false);
        document.querySelectorAll('.nav-item').forEach(b => b.classList.toggle('active', b.dataset.page === 'dashboard'));
        renderDashboard();
    } else if (msg.action === 'openAdmin') {
        App.classList.remove('hidden');
        setMode(true);
        document.querySelectorAll('.nav-item').forEach(b => b.classList.toggle('active', b.dataset.page === 'admin'));
        renderAdmin();
    } else if (msg.action === 'close') {
        App.classList.add('hidden');
    }
});
