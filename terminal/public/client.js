(() => {
  const statusEl = document.getElementById('status');
  const dimsEl = document.getElementById('dims');
  const reconnectBtn = document.getElementById('reconnect');
  const clearBtn = document.getElementById('clear');
  const terminalEl = document.getElementById('terminal');
  const vncFrame = document.getElementById('vnc-frame');
  const reloadVncBtn = document.getElementById('reload-vnc');
  const vncStatusEl = document.getElementById('vnc-status');

  const term = new Terminal({
    cursorBlink: true,
    fontFamily: 'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", "Courier New", monospace',
    fontSize: 14,
    lineHeight: 1.2,
    theme: {
      background: '#0b0f14',
      foreground: '#d7e1ea',
      cursor: '#4cc38a',
      selectionBackground: '#2a4a5f',
      black: '#0b0f14',
      red: '#e06c75',
      green: '#98c379',
      yellow: '#e5c07b',
      blue: '#61afef',
      magenta: '#c678dd',
      cyan: '#56b6c2',
      white: '#d7e1ea',
      brightBlack: '#5c6370',
      brightRed: '#f28b93',
      brightGreen: '#b5e08a',
      brightYellow: '#f0d38a',
      brightBlue: '#7dc0ff',
      brightMagenta: '#dea3f0',
      brightCyan: '#7fd7e3',
      brightWhite: '#ffffff',
    },
  });

  const fitAddon = new FitAddon.FitAddon();
  const webLinksAddon = new WebLinksAddon.WebLinksAddon();
  term.loadAddon(fitAddon);
  term.loadAddon(webLinksAddon);
  term.open(terminalEl);

  let socket = null;
  let reconnectTimer = null;
  let manuallyClosed = false;

  function setStatus(text, cls) {
    statusEl.textContent = text;
    statusEl.className = 'status ' + (cls || '');
  }

  function wsUrl() {
    const proto = window.location.protocol === 'https:' ? 'wss' : 'ws';
    return `${proto}://${window.location.host}/ws`;
  }

  function fitAndNotify() {
    try {
      fitAddon.fit();
    } catch {
      // ignore fit errors during layout transitions
    }
    const dims = { cols: term.cols, rows: term.rows };
    dimsEl.textContent = `${dims.cols}x${dims.rows}`;
    if (socket && socket.readyState === WebSocket.OPEN) {
      socket.send(JSON.stringify({ type: 'resize', cols: dims.cols, rows: dims.rows }));
    }
  }

  function connect() {
    manuallyClosed = false;
    clearTimeout(reconnectTimer);

    const url = wsUrl();
    setStatus('Connecting…');
    socket = new WebSocket(url);

    socket.addEventListener('open', () => {
      setStatus('Connected', 'ok');
      fitAndNotify();
      term.focus();
    });

    socket.addEventListener('message', (event) => {
      let msg;
      try {
        msg = JSON.parse(event.data);
      } catch {
        term.write(String(event.data));
        return;
      }
      if (msg.type === 'output' && typeof msg.data === 'string') {
        term.write(msg.data);
      } else if (msg.type === 'exit') {
        setStatus(`Process exited (${msg.exitCode ?? 'unknown'})`, 'err');
      }
    });

    socket.addEventListener('close', () => {
      if (manuallyClosed) {
        setStatus('Disconnected', 'err');
        return;
      }
      setStatus('Disconnected. Reconnecting…', 'err');
      reconnectTimer = setTimeout(connect, 1500);
    });

    socket.addEventListener('error', () => {
      setStatus('Connection error', 'err');
    });
  }

  term.onData((data) => {
    if (socket && socket.readyState === WebSocket.OPEN) {
      socket.send(JSON.stringify({ type: 'input', data }));
    }
  });

  // Handle terminal resize
  window.addEventListener('resize', () => {
    // Debounce a bit for smoother layout
    window.clearTimeout(window.__termFitTimer);
    window.__termFitTimer = window.setTimeout(fitAndNotify, 60);
  });

  reconnectBtn.addEventListener('click', () => {
    manuallyClosed = true;
    if (socket) {
      try { socket.close(); } catch {}
    }
    term.reset();
    connect();
  });

  clearBtn.addEventListener('click', () => {
    term.clear();
  });

  function reloadVnc() {
    if (!vncFrame) return;
    const base = '/novnc/vnc.html?autoconnect=1&resize=scale&path=websockify';
    vncFrame.src = `${base}&_ts=${Date.now()}`;
    if (vncStatusEl) vncStatusEl.textContent = 'Desktop: reloading…';
  }

  if (reloadVncBtn) reloadVncBtn.addEventListener('click', reloadVnc);
  if (vncFrame) {
    vncFrame.addEventListener('load', () => {
      if (vncStatusEl) vncStatusEl.textContent = 'Desktop: frame loaded (connects via /websockify)';
    });
  }

  // Initial fit after layout settles
  requestAnimationFrame(() => {
    fitAndNotify();
    connect();
  });
})();
