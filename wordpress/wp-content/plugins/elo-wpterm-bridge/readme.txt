=== eLO WPTerm -> Render Bridge ===
Contributors: eLO
Tags: terminal, wpterm, shell, websocket, novnc
Requires at least: 6.0
Tested up to: 7.1
Requires PHP: 8.0
Stable tag: 1.0.0
License: GPLv2 or later

Run WPTerm commands on a remote eLO Render backend (node-pty / WebSocket terminal + noVNC desktop) from Pantheon WordPress.

== Description ==

Pantheon does not run Docker, Node.js daemons, WebSocket servers, or Xvfb/VNC.
This plugin bridges the WordPress WPTerm plugin to an eLO Render deployment over
an authenticated HTTPS endpoint (`POST /api/exec`) so commands executed in
Tools > WPTerm run on the Render Linux container.

Also includes `wp elo status`, `wp elo exec`, `wp elo configure` WP-CLI commands
(usable via Terminus `remote:wp`) and an admin page under Tools > eLO Bridge.

== Installation ==

1. Copy `wp-content/plugins/elo-wpterm-bridge` into your Pantheon WordPress `wp-content/plugins/`.
2. Install and activate the official WPTerm plugin (`wpterm`).
3. Activate this plugin.
4. Set `ELO_RENDER_URL` and `ELO_RENDER_TOKEN` in `wp-config.php` or Pantheon env vars
   (matching `ELO_RENDER_TOKEN` on Render), or run `wp elo configure --url=... --token=...`.
5. In Tools > WPTerm run:
   `php /code/wp-content/plugins/elo-wpterm-bridge/bin/elo.php "whoami"`

== Security ==

* The shared token grants shell execution on the Render container; keep it secret
  (never commit it; set `sync: false` in Render, use Pantheon env vars).
* Enable WPTerm password protection, restrict WPTerm to administrators, and protect
  `/wp-content/uploads/elo-bridge/*` from public web access in `pantheon.yml`.
