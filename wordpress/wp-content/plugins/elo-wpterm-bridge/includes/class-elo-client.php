<?php
/**
 * HTTP client for the Render eLO exec bridge.
 *
 * @package ELO_WPTerm_Bridge
 */

if ( ! defined( 'ABSPATH' ) ) {
	exit;
}

class ELO_Bridge_Client {

	/**
	 * Resolve Render URL and shared token from constants, Pantheon env vars, or
	 * the local config file written by `wp elo configure`.
	 *
	 * @return array{url:string,token:string,source:string}
	 */
	public static function config(): array {
		$url   = '';
		$token = '';
		$source = 'wp-config';

		if ( defined( 'ELO_RENDER_URL' ) && ELO_RENDER_URL ) {
			$url = rtrim( (string) ELO_RENDER_URL, '/' );
		}
		if ( defined( 'ELO_RENDER_TOKEN' ) && ELO_RENDER_TOKEN ) {
			$token = (string) ELO_RENDER_TOKEN;
		}

		if ( ! $url ) {
			$env_url = getenv( 'ELO_RENDER_URL' );
			if ( $env_url ) {
				$url = rtrim( $env_url, '/' );
				$source = 'env';
			}
		}
		if ( ! $token ) {
			$env_token = getenv( 'ELO_RENDER_TOKEN' );
			if ( $env_token ) {
				$token = $env_token;
				$source = 'env';
			}
		}

		$config_file = self::config_file();
		if ( ( ! $url || ! $token ) && is_readable( $config_file ) ) {
			$data = json_decode( (string) file_get_contents( $config_file ), true );
			if ( is_array( $data ) ) {
				if ( ! $url && ! empty( $data['url'] ) ) {
					$url = rtrim( (string) $data['url'], '/' );
					$source = 'config-file';
				}
				if ( ! $token && ! empty( $data['token'] ) ) {
					$token = (string) $data['token'];
					$source = 'config-file';
				}
			}
		}

		return array(
			'url'    => $url,
			'token'  => $token,
			'source' => $source,
		);
	}

	/**
	 * Path to the local (gitignored, 0600) config file inside uploads.
	 */
	public static function config_file(): string {
		return WP_CONTENT_DIR . '/uploads/elo-bridge/config.json';
	}

	/**
	 * Save URL/token into uploads/elo-bridge/config.json (0600).
	 *
	 * @return true|WP_Error
	 */
	public static function save_config( string $url, string $token ) {
		$url = rtrim( trim( $url ), '/' );
		if ( ! preg_match( '#^https?://#i', $url ) ) {
			return new WP_Error( 'elo_invalid_url', 'Render URL must start with https:// (or http:// for local testing).' );
		}
		$dir = dirname( self::config_file() );
		if ( ! wp_mkdir_p( $dir ) ) {
			return new WP_Error( 'elo_mkdir_failed', 'Could not create uploads/elo-bridge directory.' );
		}
		$json = wp_json_encode(
			array(
				'url'   => $url,
				'token' => $token,
			),
			JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES
		);
		if ( false === file_put_contents( self::config_file(), $json . "\n" ) ) {
			return new WP_Error( 'elo_write_failed', 'Could not write config file.' );
		}
		@chmod( self::config_file(), 0600 );
		return true;
	}

	/**
	 * Check Render backend health.
	 *
	 * @return array{ok:bool,data:array|string}
	 */
	public static function health(): array {
		$cfg = self::config();
		if ( ! $cfg['url'] ) {
			return array( 'ok' => false, 'data' => 'ELO_RENDER_URL is not configured.' );
		}
		$response = wp_remote_get( $cfg['url'] . '/healthz', array( 'timeout' => 15 ) );
		if ( is_wp_error( $response ) ) {
			return array( 'ok' => false, 'data' => $response->get_error_message() );
		}
		$code = (int) wp_remote_retrieve_response_code( $response );
		$body = wp_remote_retrieve_body( $response );
		return array(
			'ok'   => 200 === $code,
			'data' => array( 'status' => $code, 'body' => $body ),
		);
	}

	/**
	 * Execute a command on the Render backend.
	 *
	 * @return array{ok:bool,exit_code:int,output:string,error:string}
	 */
	public static function exec( string $command, int $timeout = 90 ): array {
		$cfg = self::config();
		if ( ! $cfg['url'] || ! $cfg['token'] ) {
			return array(
				'ok'        => false,
				'exit_code' => 2,
				'output'    => '',
				'error'     => 'Set ELO_RENDER_URL and ELO_RENDER_TOKEN in wp-config.php / Pantheon env vars, or run `wp elo configure --url=... --token=...`.',
			);
		}

		$response = wp_remote_post(
			$cfg['url'] . '/api/exec',
			array(
				'timeout' => $timeout,
				'headers' => array(
					'Authorization' => 'Bearer ' . $cfg['token'],
					'Content-Type'  => 'text/plain; charset=utf-8',
					'Accept'        => 'text/plain',
				),
				'body'    => $command,
			)
		);

		if ( is_wp_error( $response ) ) {
			return array(
				'ok'        => false,
				'exit_code' => 1,
				'output'    => '',
				'error'     => $response->get_error_message(),
			);
		}

		$code      = (int) wp_remote_retrieve_response_code( $response );
		$body      = (string) wp_remote_retrieve_body( $response );
		$exit_code = (int) wp_remote_retrieve_header( $response, 'x-elo-exit-code' );

		if ( 200 !== $code ) {
			return array(
				'ok'        => false,
				'exit_code' => $exit_code ?: 1,
				'output'    => $body,
				'error'     => sprintf( 'Render returned HTTP %d', $code ),
			);
		}

		return array(
			'ok'        => 0 === $exit_code,
			'exit_code' => $exit_code,
			'output'    => $body,
			'error'     => '',
		);
	}
}
