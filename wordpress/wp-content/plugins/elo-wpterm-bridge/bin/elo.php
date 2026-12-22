<?php
/**
 * eLO WPTerm -> Render bridge CLI helper (pure PHP, no WordPress bootstrap needed).
 *
 * Usage inside WPTerm:
 *   php /code/wp-content/plugins/elo-wpterm-bridge/bin/elo.php "whoami && pwd"
 *
 * Reads ELO_RENDER_URL / ELO_RENDER_TOKEN from environment, wp-config.php
 * constants, or uploads/elo-bridge/config.json written by `wp elo configure`.
 */

$config_file = getenv( 'ELO_BRIDGE_CONFIG' ) ?: dirname( __DIR__, 3 ) . '/uploads/elo-bridge/config.json';
$wp_config   = dirname( __DIR__, 4 ) . '/wp-config.php';

$url   = (string) ( getenv( 'ELO_RENDER_URL' ) ?: '' );
$token = (string) ( getenv( 'ELO_RENDER_TOKEN' ) ?: '' );

if ( ( ! $url || ! $token ) && is_readable( $config_file ) ) {
	$data = json_decode( (string) file_get_contents( $config_file ), true );
	if ( is_array( $data ) ) {
		$url   = $url ?: (string) ( $data['url'] ?? '' );
		$token = $token ?: (string) ( $data['token'] ?? '' );
	}
}

if ( ( ! $url || ! $token ) && is_readable( $wp_config ) ) {
	$src = (string) file_get_contents( $wp_config );
	foreach ( array( 'ELO_RENDER_URL' => &$url, 'ELO_RENDER_TOKEN' => &$token ) as $const => &$target ) {
		if ( ! $target && preg_match( '/define\s*\(\s*[\'"]' . preg_quote( $const, '/' ) . '[\'"]\s*,\s*([^)]+)\)/', $src, $m ) ) {
			$value = trim( $m[1] );
			if ( preg_match( '/^[\'"](.*)[\'"]$/s', $value, $q ) ) {
				$value = $q[1];
			}
			$target = $value;
		}
	}
	unset( $target );
}

$url   = rtrim( $url, '/' );
if ( ! $url || ! $token ) {
	fwrite( STDERR, "elo: ELO_RENDER_URL / ELO_RENDER_TOKEN not configured (set env vars or run: wp elo configure --url=... --token=...)\n" );
	exit( 2 );
}

$command = implode( ' ', array_slice( $argv, 1 ) );
if ( '' === trim( $command ) ) {
	fwrite( STDERR, "usage: php elo.php \"<command>\"\n" );
	exit( 2 );
}

$headers = array(
	'Authorization: Bearer ' . $token,
	'Content-Type: text/plain; charset=utf-8',
	'Accept: text/plain',
);

$context = stream_context_create(
	array(
		'http' => array(
			'method'        => 'POST',
			'header'        => implode( "\r\n", $headers ),
			'content'       => $command,
			'timeout'       => 120,
			'ignore_errors' => true,
		),
		'ssl'  => array( 'verify_peer' => true, 'verify_peer_name' => true ),
	)
);

$response = @file_get_contents( $url . '/api/exec', false, $context );
if ( false === $response ) {
	$error = error_get_last();
	fwrite( STDERR, 'elo: request failed: ' . ( $error['message'] ?? 'unknown error' ) . "\n" );
	exit( 1 );
}

$status_line = $http_response_header[0] ?? '';
$http_code   = (int) ( preg_match( '/\s(\d{3})\s/', $status_line, $m ) ? $m[1] : 0 );
$exit_code   = 0;
foreach ( $http_response_header as $header ) {
	if ( preg_match( '/^X-ELO-Exit-Code:\s*(\d+)/i', $header, $m ) ) {
		$exit_code = (int) $m[1];
	}
}

echo $response;
if ( 200 !== $http_code ) {
	fwrite( STDERR, "elo: Render returned HTTP {$http_code}\n" );
	exit( $exit_code ?: 1 );
}
exit( $exit_code );
