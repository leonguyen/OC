(() => {
  const statusEl = document.getElementById('status');
  const dimsEl = document.getElementById('dims');
  const reconnectBtn = document.getElementById('reconnect');
  const clearBtn = document.getElementById('clear');
  const terminalEl = document.getElementById('terminal');

  const term = new Terminal({
    cursorBlink: true,
    fontFamily: 'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", "Courier New", monospace',
    fontSize: 14,
    lineHeight: 1.2,
    theme: {
      background: '#ffffff',
      foreground: '#24292f',
      cursor: '#0969da',
      selectionBackground: '#add6ff',
      black: '#24292f',
      red: '#cf222e',
      green: '#116329',
      yellow: '#9a6700',
      blue: '#0969da',
      magenta: '#8250df',
      cyan: '#1b7c83',
      white: '#6e7781',
      brightBlack: '#57606a',
      brightRed: '#a40e26',
      brightGreen: '#1a7f37',
      brightYellow: '#633c01',
      brightBlue: '#218bff',
      brightMagenta: '#a475f9',
      brightCyan: '#3192aa',
      brightWhite: '#8c959f',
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
    if (dimsEl) dimsEl.textContent = `${term.cols}x${term.rows}`;
    if (socket && socket.readyState === WebSocket.OPEN) {
      socket.send(JSON.stringify({ type: 'resize', cols: term.cols, rows: term.rows }));
    }
  }

  function connect() {
    manuallyClosed = false;
    clearTimeout(reconnectTimer);

    setStatus('Connecting…');
    socket = new WebSocket(wsUrl());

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

  window.addEventListener('resize', () => {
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

  clearBtn.addEventListener('click', () => term.clear());

  requestAnimationFrame(() => {
    fitAndNotify();
    connect();
  });
})();
