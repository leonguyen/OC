<?php
/**
 * Plugin Name: eLO WPTerm -> Render Bridge
 * Description: Runs commands typed in WPTerm on the remote eLO Render backend (node-pty / WebSocket terminal + noVNC desktop).
 * Version: 1.0.0
 * Requires PHP: 8.0
 * Author: eLO
 * License: GPLv2 or later
 * Text Domain: elo-wpterm-bridge
 *
 * Configure ELO_RENDER_URL and ELO_RENDER_TOKEN in wp-config.php or Pantheon
 * environment variables (same token as ELO_RENDER_TOKEN on Render).
 *
 * In WPTerm (Tools > WPTerm), run:
 *   php /code/wp-content/plugins/elo-wpterm-bridge/bin/elo.php "whoami"
 * or:
 *   /code/wp-content/plugins/elo-wpterm-bridge/bin/elo whoami
 */

if ( ! defined( 'ABSPATH' ) ) {
	exit;
}

define( 'ELO_WPTERM_BRIDGE_FILE', __FILE__ );
define( 'ELO_WPTERM_BRIDGE_DIR', plugin_dir_path( __FILE__ ) );

require_once ELO_WPTERM_BRIDGE_DIR . 'includes/class-elo-client.php';

/**
 * Register admin settings page under Tools.
 */
add_action(
	'admin_menu',
	function (): void {
		add_management_page(
			'eLO WPTerm Bridge',
			'eLO Bridge',
			'manage_options',
			'elo-wpterm-bridge',
			'elo_wpterm_bridge_render_page'
		);
	}
);

/**
 * Settings page: shows configuration status and WPTerm usage.
 */
function elo_wpterm_bridge_render_page(): void {
	if ( ! current_user_can( 'manage_options' ) ) {
		wp_die( esc_html__( 'Not allowed', 'elo-wpterm-bridge' ) );
	}
	$cfg       = ELO_Bridge_Client::config();
	$health    = ELO_Bridge_Client::health();
	$has_token = ! empty( $cfg['token'] );
	$helper    = ELO_WPTERM_BRIDGE_DIR . 'bin/elo';
	$helper_php = ELO_WPTERM_BRIDGE_DIR . 'bin/elo.php';
	?>
	<div class="wrap">
		<h1>eLO WPTerm &rarr; Render Bridge</h1>
		<p>Runs commands entered in <strong>Tools &rarr; WPTerm</strong> on the remote eLO Render backend
			(<code>node-pty</code> / <code>/bin/bash</code>), and opens the noVNC desktop served by Render.</p>

		<h2>Configuration</h2>
		<table class="widefat striped">
			<tbody>
				<tr><th>Render URL</th><td><code><?php echo esc_html( $cfg['url'] ?: '(not set)' ); ?></code></td></tr>
				<tr><th>Shared token</th><td><?php echo $has_token ? esc_html( 'Configured (via ' . $cfg['source'] . ')' ) : '<span style="color:#b32d2e">Not configured</span>'; ?></td></tr>
				<tr><th>Render health</th><td><?php echo $health['ok'] ? '<span style="color:#00a32a">OK</span>' : '<span style="color:#b32d2e">' . esc_html( is_string( $health['data'] ) ? $health['data'] : wp_json_encode( $health['data'] ) ) . '</span>'; ?></td></tr>
			</tbody>
		</table>
		<p>Set <code>ELO_RENDER_URL</code> and <code>ELO_RENDER_TOKEN</code> in <code>wp-config.php</code> or bump them with
			Terminus: <code>terminus env:env-var:set &lt;site&gt;.dev ELO_RENDER_URL https://your-render-service.onrender.com</code>
			and <code>terminus env:env-var:set &lt;site&gt;.dev ELO_RENDER_TOKEN &lt;same-secret-as-render&gt;</code>.</p>

		<h2>Use inside WPTerm</h2>
		<pre>php <?php echo esc_html( $helper_php ); ?> "whoami"
<?php echo esc_html( $helper ); ?> whoami
<?php echo esc_html( $helper ); ?> "pwd &amp;&amp; ls -la"</pre>
		<p>Or from WP-CLI / Terminus: <code>terminus remote:wp &lt;site&gt;.dev -- elo exec "whoami"</code>,
			<code>terminus remote:wp &lt;site&gt;.dev -- elo status</code>,
			<code>terminus remote:wp &lt;site&gt;.dev -- elo configure --url=https://your-service.onrender.com --token=SECRET</code>.</p>

		<h2>Render web UIs</h2>
		<p>Terminal: <a href="<?php echo esc_url( $cfg['url'] . '/' ); ?>" target="_blank" rel="noopener">/ (xterm.js)</a> &middot;
			Desktop: <a href="<?php echo esc_url( $cfg['url'] . '/novnc.html' ); ?>" target="_blank" rel="noopener">/novnc.html (noVNC)</a></p>

		<h2>Test connection</h2>
		<p><button type="button" class="button button-primary" id="elo-bridge-test">Test Render exec</button>
			<span id="elo-bridge-result"></span></p>
	</div>
	<script>
	document.getElementById('elo-bridge-test').addEventListener('click', function () {
		var out = document.getElementById('elo-bridge-result');
		out.textContent = 'Running…';
		fetch(ajaxurl, {
			method: 'POST',
			credentials: 'same-origin',
			headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
			body: new URLSearchParams({ action: 'elo_bridge_test', _ajax_nonce: '<?php echo esc_js( wp_create_nonce( 'elo_bridge_test' ) ); ?>' })
		}).then(function (r) { return r.json(); }).then(function (d) {
			out.textContent = d.success ? ('OK: ' + (d.data && d.data.output ? d.data.output.trim() : 'connected')) : ('Error: ' + (d.data || 'unknown'));
		}).catch(function (e) { out.textContent = 'Error: ' + e.message; });
	});
	</script>
	<?php
}

/**
 * AJAX test endpoint.
 */
add_action(
	'wp_ajax_elo_bridge_test',
	function (): void {
		if ( ! current_user_can( 'manage_options' ) ) {
			wp_send_json_error( 'Forbidden', 403 );
		}
		check_ajax_referer( 'elo_bridge_test' );
		$result = ELO_Bridge_Client::exec( 'echo ELO_BRIDGE_OK' );
		if ( ! $result['ok'] ) {
			wp_send_json_error( $result['error'] ?: $result['output'] );
		}
		wp_send_json_success( $result );
	}
);

/**
 * WP-CLI integration (wp elo status | exec | configure).
 */
if ( defined( 'WP_CLI' ) && WP_CLI ) {
	class ELO_Bridge_CLI {

		/** Show config + Render health. */
		public function status(): void {
			$cfg    = ELO_Bridge_Client::config();
			$health = ELO_Bridge_Client::health();
			WP_CLI::log( 'Render URL: ' . ( $cfg['url'] ?: '(not set)' ) );
			WP_CLI::log( 'Token:      ' . ( $cfg['token'] ? 'configured (' . $cfg['source'] . ')' : '(not set)' ) );
			WP_CLI::log( 'Health:     ' . ( $health['ok'] ? 'OK' : 'unavailable' ) );
			if ( ! $health['ok'] ) {
				WP_CLI::warning( is_string( $health['data'] ) ? $health['data'] : (string) wp_json_encode( $health['data'] ) );
			}
		}

		/**
		 * Execute a command on Render.
		 *
		 * ## EXAMPLES
		 *
		 *     wp elo exec "whoami && pwd"
		 *
		 * @param array<int,string> $args       Command parts.
		 * @param array<string,string> $assoc_args Options.
		 * @subcommand exec
		 */
		public function exec_cmd( array $args, array $assoc_args ): void {
			$command = implode( ' ', $args );
			if ( '' === trim( $command ) ) {
				WP_CLI::error( 'Usage: wp elo exec "<command>"' );
			}
			$result = ELO_Bridge_Client::exec( $command );
			if ( '' !== $result['output'] ) {
				WP_CLI::log( rtrim( $result['output'], "\n" ) );
			}
			if ( ! $result['ok'] ) {
				if ( '' !== $result['error'] ) {
					WP_CLI::warning( $result['error'] );
				}
				WP_CLI::halt( $result['exit_code'] ?: 1 );
			}
		}

		/**
		 * Store URL/token in uploads/elo-bridge/config.json (0600).
		 *
		 * ## OPTIONS
		 *
		 * --url=<url>
		 * : Render service base URL.
		 *
		 * --token=<token>
		 * : Shared secret matching ELO_RENDER_TOKEN on Render.
		 *
		 * @subcommand configure
		 */
		public function configure( array $args, array $assoc_args ): void {
			$url   = isset( $assoc_args['url'] ) ? (string) $assoc_args['url'] : '';
			$token = isset( $assoc_args['token'] ) ? (string) $assoc_args['token'] : '';
			if ( ! $url || ! $token ) {
				WP_CLI::error( 'Usage: wp elo configure --url=https://service.onrender.com --token=SECRET' );
			}
			$saved = ELO_Bridge_Client::save_config( $url, $token );
			if ( is_wp_error( $saved ) ) {
				WP_CLI::error( $saved->get_error_message() );
			}
			WP_CLI::success( 'Saved config to ' . ELO_Bridge_Client::config_file() );
		}
	}

	WP_CLI::add_command( 'elo', 'ELO_Bridge_CLI' );
}
