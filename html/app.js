const RESOURCE_NAME = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'troll';

const state = {
    players: [],
    selectedPlayerId: null,
    pedModels: [],
    morphCategory: 'all',
    npcDestinations: [],
    selectedVehicle: null,
    vehicleState: {}
};

async function nuiPost(event, data = {}) {
    try {
        const res = await fetch(`https://${RESOURCE_NAME}/${event}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data)
        });
        return await res.json().catch(() => ({}));
    } catch {
        return {};
    }
}

const trollOverlay = document.getElementById('troll-overlay');
const blindfoldOverlay = document.getElementById('blindfold-overlay');
const pickerHud = document.getElementById('picker-hud');
const controlHud = document.getElementById('control-hud');
const toastEl = document.getElementById('troll-toast');
let toastTimer = null;

function showToast(msg, title = 'แพร') {
    document.getElementById('toast-title').textContent = title;
    document.getElementById('toast-msg').textContent = msg;
    toastEl.classList.remove('hidden');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toastEl.classList.add('hidden'), 3200);
}

function switchTab(tabName) {
    document.querySelectorAll('.mode-tab').forEach(btn => {
        btn.classList.toggle('active', btn.dataset.tab === tabName);
    });
    document.querySelectorAll('.tab-pane').forEach(pane => {
        pane.classList.toggle('active', pane.id === `tab-${tabName}`);
    });
}

// =========================================================================
// MESSAGE HANDLER FROM LUA
// =========================================================================
window.addEventListener('message', (e) => {
    const msg = e.data;
    if (!msg || !msg.action) return;

    if (msg.action === 'openMenu') {
        trollOverlay.classList.remove('hidden');
        if (msg.tab) switchTab(msg.tab);
    } else if (msg.action === 'closeMenu') {
        trollOverlay.classList.add('hidden');
    } else if (msg.action === 'setBlindfold') {
        blindfoldOverlay.classList.toggle('hidden', !msg.active);
    } else if (msg.action === 'setPickerHud') {
        pickerHud.classList.toggle('hidden', !msg.active);
    } else if (msg.action === 'setControlHud') {
        controlHud.classList.toggle('hidden', !msg.active);
        if (msg.active) {
            const isRemote = msg.mode === 'REMOTE_DRIVE';
            document.getElementById('ch-title').textContent = isRemote ? 'REMOTE DRIVE' : 'POSSESS MODE';
            document.getElementById('ch-sub').textContent = isRemote ? 'กำลังคุมรถแทนผู้เล่น' : 'กำลังสิงร่างเป้าหมาย';
        }
    } else if (msg.action === 'toast') {
        showToast(msg.message);
    } else if (msg.action === 'menuData') {
        const d = msg.data || {};
        state.players = d.players || [];
        state.pedModels = d.pedModels || [];
        state.npcDestinations = d.npcDestinations || [];
        if (d.vehicleState) state.vehicleState = d.vehicleState;

        document.getElementById('online-count').textContent = state.players.length;
        renderPlayers();
        renderMorphModels();
        renderNpcDestinations();
        renderSelectedPlayer();
        renderVehicleState();
    } else if (msg.action === 'syncPlayerState') {
        const p = state.players.find(x => x.id === msg.targetId);
        if (p) {
            p.trolls = msg.state || {};
            let cnt = 0;
            Object.values(p.trolls).forEach(v => { if (v) cnt++; });
            p.activeCount = cnt;
        }
        renderPlayers();
        if (state.selectedPlayerId === msg.targetId) {
            renderSelectedPlayer();
        }
    } else if (msg.action === 'vehicleSelected') {
        state.selectedVehicle = msg.vehicle;
        renderSelectedVehicle();
        showToast(`เลือกรถ ${msg.vehicle.model} (${msg.vehicle.plate.trim()}) แล้ว`);
    } else if (msg.action === 'syncVehicleState') {
        if (state.selectedVehicle && state.selectedVehicle.netId === msg.vehNetId) {
            state.vehicleState = msg.state || {};
            renderVehicleState();
        }
    }
});

// =========================================================================
// PLAYER LIST & SELECTION
// =========================================================================
function renderPlayers() {
    const query = document.getElementById('player-search').value.trim().toLowerCase();
    const listEl = document.getElementById('player-list');
    listEl.innerHTML = '';

    const filtered = state.players.filter(p =>
        p.name.toLowerCase().includes(query) || String(p.id).includes(query)
    );

    filtered.forEach(p => {
        const item = document.createElement('div');
        item.className = `player-item${state.selectedPlayerId === p.id ? ' active' : ''}`;
        item.innerHTML = `
            <div class="pi-left">
                <span class="pi-id">${p.id}</span>
                <span class="pi-name">${escapeHtml(p.name)}</span>
            </div>
            <div class="pi-badges">
                ${p.inVehicle ? '<span class="badge-veh" title="อยู่ในรถ">🚗</span>' : ''}
                ${p.activeCount > 0 ? `<span class="badge-troll">${p.activeCount}</span>` : ''}
            </div>
        `;
        item.addEventListener('click', () => {
            state.selectedPlayerId = p.id;
            renderPlayers();
            renderSelectedPlayer();
        });
        listEl.appendChild(item);
    });
}

function renderSelectedPlayer() {
    const emptyEl = document.getElementById('no-player-selected');
    const ctrlEl = document.getElementById('player-controls');
    const p = state.players.find(x => x.id === state.selectedPlayerId);

    if (!p) {
        emptyEl.classList.remove('hidden');
        ctrlEl.classList.add('hidden');
        return;
    }

    emptyEl.classList.add('hidden');
    ctrlEl.classList.remove('hidden');

    document.getElementById('sel-avatar').textContent = (p.name[0] || 'P').toUpperCase();
    document.getElementById('sel-name').textContent = p.name;
    document.getElementById('sel-id').textContent = `ID ${p.id}`;
    document.getElementById('sel-meta').textContent = `Ping: ${p.ping} ms ${p.inVehicle ? `• อยู่ในรถ (${(p.vehPlate || '').trim()})` : '• เดินเท้า'}`;

    const pickVehBtn = document.getElementById('btn-pick-target-veh');
    pickVehBtn.classList.toggle('hidden', !p.inVehicle);

    const trolls = p.trolls || {};
    document.querySelectorAll('#player-toggles-grid .troll-card').forEach(card => {
        const key = card.dataset.key;
        card.classList.toggle('active', !!trolls[key]);
    });
}

function renderMorphModels() {
    const grid = document.getElementById('morph-grid');
    grid.innerHTML = '';
    const list = state.pedModels.filter(m => state.morphCategory === 'all' || m.cat === state.morphCategory);

    list.forEach(m => {
        const btn = document.createElement('button');
        btn.className = 'morph-btn';
        btn.textContent = m.label;
        btn.addEventListener('click', () => {
            if (!state.selectedPlayerId) return;
            nuiPost('actionPlayerTroll', {
                targetId: state.selectedPlayerId,
                act: 'morph',
                payload: { model: m.model }
            });
            showToast(`เปลี่ยนร่างเป้าหมายเป็น ${m.label}`);
        });
        grid.appendChild(btn);
    });
}

// =========================================================================
// VEHICLE TAB RENDERERS
// =========================================================================
function renderSelectedVehicle() {
    const wrap = document.getElementById('veh-controls-wrap');
    const modelEl = document.getElementById('veh-model-label');
    const metaEl = document.getElementById('veh-meta-label');

    if (!state.selectedVehicle) {
        wrap.classList.add('disabled-panel');
        modelEl.textContent = 'ยังไม่ได้เลือกรถเป้าหมาย';
        metaEl.textContent = 'กดปุ่ม "ชี้เมาส์เลือกรถ" แล้วเลื่อนเมาส์ไปชี้ที่รถคันนั้น ระบบจะเลือกให้อัตโนมัติ';
        return;
    }

    wrap.classList.remove('disabled-panel');
    modelEl.textContent = `${state.selectedVehicle.model} [ทะเบียน: ${(state.selectedVehicle.plate || '').trim()}]`;
    metaEl.textContent = `คนขับ: ${state.selectedVehicle.driver} • NetID: ${state.selectedVehicle.netId}`;
}

function renderVehicleState() {
    const vs = state.vehicleState || {};
    document.querySelectorAll('#veh-toggles-grid .troll-card').forEach(card => {
        const key = card.dataset.vkey;
        card.classList.toggle('active', !!vs[key]);
    });

    const npcActive = !!vs.npc_driver;
    const npcBadge = document.getElementById('npc-drive-badge');
    npcBadge.textContent = npcActive ? 'กำลังขับอยู่' : 'ปิดอยู่';
    npcBadge.classList.toggle('active', npcActive);
    document.getElementById('btn-npc-start').classList.toggle('hidden', npcActive);
    document.getElementById('btn-npc-stop').classList.toggle('hidden', !npcActive);

    const remoteActive = !!vs.remote_control;
    const remoteBadge = document.getElementById('remote-drive-badge');
    remoteBadge.textContent = remoteActive ? 'กำลังคุมอยู่' : 'ปิดอยู่';
    remoteBadge.classList.toggle('active', remoteActive);
    document.getElementById('btn-remote-drive').textContent = remoteActive ? 'ออกจากโหมดคุมรถ' : 'เข้าสู่โหมดคุมรถคันนี้';
}

function renderNpcDestinations() {
    const sel = document.getElementById('npc-dest-select');
    if (sel.options.length > 0) return;
    state.npcDestinations.forEach(d => {
        const opt = document.createElement('option');
        opt.value = d.id;
        opt.textContent = d.label;
        sel.appendChild(opt);
    });
}

// =========================================================================
// EVENT LISTENERS
// =========================================================================
document.querySelectorAll('.mode-tab').forEach(btn => {
    btn.addEventListener('click', () => switchTab(btn.dataset.tab));
});

document.getElementById('btn-close-menu').addEventListener('click', () => nuiPost('closeMenu'));
document.getElementById('btn-refresh').addEventListener('click', () => nuiPost('refreshData'));
document.getElementById('player-search').addEventListener('input', renderPlayers);

// Player toggles
document.querySelectorAll('#player-toggles-grid .troll-card').forEach(card => {
    card.addEventListener('click', () => {
        if (!state.selectedPlayerId) return;
        nuiPost('togglePlayerTroll', {
            targetId: state.selectedPlayerId,
            key: card.dataset.key
        });
    });
});

// Pick target's vehicle directly
document.getElementById('btn-pick-target-veh').addEventListener('click', () => {
    if (!state.selectedPlayerId) return;
    nuiPost('selectTargetVehicle', { targetId: state.selectedPlayerId });
    switchTab('vehicle');
});

// Clear all player trolls
document.getElementById('btn-clear-player-trolls').addEventListener('click', () => {
    if (!state.selectedPlayerId) return;
    nuiPost('actionPlayerTroll', { targetId: state.selectedPlayerId, act: 'clear_all' });
    showToast('ล้างการแกล้งทั้งหมดของเป้าหมายแล้ว');
});

// Morph filters & custom morph & restore
document.querySelectorAll('.chip-btn').forEach(btn => {
    btn.addEventListener('click', () => {
        document.querySelectorAll('.chip-btn').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        state.morphCategory = btn.dataset.cat;
        renderMorphModels();
    });
});

document.getElementById('btn-custom-morph').addEventListener('click', () => {
    if (!state.selectedPlayerId) return;
    const model = document.getElementById('custom-morph-input').value.trim();
    if (!model) return;
    nuiPost('actionPlayerTroll', {
        targetId: state.selectedPlayerId,
        act: 'morph',
        payload: { model }
    });
    showToast(`เปลี่ยนร่างเป้าหมายเป็น ${model}`);
});

document.getElementById('btn-restore-morph').addEventListener('click', () => {
    if (!state.selectedPlayerId) return;
    nuiPost('actionPlayerTroll', { targetId: state.selectedPlayerId, act: 'restore_morph' });
    showToast('คืนร่างเดิมให้เป้าหมายแล้ว');
});

// Instant player actions
document.querySelectorAll('#tab-player .action-btn').forEach(btn => {
    btn.addEventListener('click', () => {
        if (!state.selectedPlayerId) return;
        nuiPost('actionPlayerTroll', {
            targetId: state.selectedPlayerId,
            act: btn.dataset.act,
            payload: btn.dataset.sound ? { sound: btn.dataset.sound } : undefined
        });
    });
});

// Vehicle mouse picker
document.getElementById('btn-pick-vehicle').addEventListener('click', () => {
    nuiPost('startVehiclePicker');
});

// Clear all vehicle trolls
document.getElementById('btn-clear-veh-trolls').addEventListener('click', () => {
    if (!state.selectedVehicle) return;
    nuiPost('actionVehicleTroll', { vehNetId: state.selectedVehicle.netId, act: 'clear_all_veh' });
    showToast('ล้างการแกล้งรถทั้งหมดแล้ว');
});

// Vehicle toggles
document.querySelectorAll('#veh-toggles-grid .troll-card').forEach(card => {
    card.addEventListener('click', () => {
        if (!state.selectedVehicle) return;
        nuiPost('toggleVehicleTroll', {
            vehNetId: state.selectedVehicle.netId,
            key: card.dataset.vkey
        });
    });
});

// Vehicle instant actions
document.querySelectorAll('#tab-vehicle .action-btn').forEach(btn => {
    btn.addEventListener('click', () => {
        if (!state.selectedVehicle) return;
        nuiPost('actionVehicleTroll', {
            vehNetId: state.selectedVehicle.netId,
            act: btn.dataset.vact
        });
    });
});

// NPC Driver
document.getElementById('btn-npc-start').addEventListener('click', () => {
    if (!state.selectedVehicle) return;
    const sel = document.getElementById('npc-dest-select');
    nuiPost('npcDriveStart', {
        vehNetId: state.selectedVehicle.netId,
        destId: sel.value,
        destLabel: sel.options[sel.selectedIndex]?.text || ''
    });
});

document.getElementById('btn-npc-stop').addEventListener('click', () => {
    if (!state.selectedVehicle) return;
    nuiPost('npcDriveStop', { vehNetId: state.selectedVehicle.netId });
});

// Remote Drive
document.getElementById('btn-remote-drive').addEventListener('click', () => {
    if (!state.selectedVehicle) return;
    nuiPost('toggleRemoteDrive', { vehNetId: state.selectedVehicle.netId });
});

// Prevent character movement while typing in input fields
['player-search', 'custom-morph-input'].forEach(id => {
    const el = document.getElementById(id);
    if (!el) return;
    el.addEventListener('focus', () => nuiPost('setInputTyping', { typing: true }));
    el.addEventListener('blur', () => nuiPost('setInputTyping', { typing: false }));
});

// ESC to close
window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !trollOverlay.classList.contains('hidden')) {
        nuiPost('closeMenu');
    }
});

function escapeHtml(str) {
    return String(str).replace(/[&<>"']/g, s => ({
        '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
    }[s]));
}
