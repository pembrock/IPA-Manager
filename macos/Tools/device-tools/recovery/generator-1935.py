import difflib, sys
from pathlib import Path
src, out = map(Path, sys.argv[1:])
def patch(name, edits):
    result = []
    for rel, apply in edits:
        text = (src / name / rel).read_text()
        changed = apply(text)
        assert text != changed, rel
        result.extend(difflib.unified_diff(text.splitlines(True), changed.splitlines(True), 'a/'+rel, 'b/'+rel))
    (out/(name+'.patch')).write_text(''.join(result))
patch('mbedtls', [
 ('include/mbedtls/x509_crt.h', lambda s: s.replace('#include "mbedtls/x509.h"', '#include "mbedtls/x509.h"\n\n/* IPA Manager USB lockdown compatibility, scoped to the calling thread. */\nint ipa_x509_allow_empty_issuer(int enabled);', 1)),
 ('library/x509_crt.c', lambda s: s.replace('    if ((ret = mbedtls_x509_get_name(&p, p + len, &crt->issuer)) != 0) {','    if ((len || !ipa_allow_empty_issuer) &&\n        (ret = mbedtls_x509_get_name(&p, p + len, &crt->issuer)) != 0) {',1).replace('/*\n *  Parse a single DER formatted certificate', '/*\n *  Parse a single DER formatted certificate',1) if False else s.replace('#include "common.h"', '''#include "common.h"

static _Thread_local int ipa_allow_empty_issuer;
int ipa_x509_allow_empty_issuer(int enabled)
{
    int previous = ipa_allow_empty_issuer;
    ipa_allow_empty_issuer = enabled;
    return previous;
}''',1).replace('    if ((ret = mbedtls_x509_get_name(&p, p + len, &crt->issuer)) != 0) {','    if ((len || !ipa_allow_empty_issuer) &&\n        (ret = mbedtls_x509_get_name(&p, p + len, &crt->issuer)) != 0) {',1))])
def idevice(s):
    s=s.replace('new_connection->type = CONNECTION_USBMUXD;', 'new_connection->type = CONNECTION_USBMUXD;\n\t\tnew_connection->port = port;').replace('new_connection->type = CONNECTION_NETWORK;', 'new_connection->type = CONNECTION_NETWORK;\n\t\tnew_connection->port = port;')
    marker='static int _mbedtls_f_rng('
    loc=s.index(marker)
    s=s[:loc]+'''struct lockdown_peer_pin {
	mbedtls_x509_crt paired;
	int matched;
};

static int verify_lockdown_peer(void *ctx, mbedtls_x509_crt *cert, int depth, uint32_t *flags)
{
	struct lockdown_peer_pin *pin = ctx;
	if (depth != 0)
		return 0;
	const mbedtls_x509_buf *expected = &pin->paired.pk_raw;
	const mbedtls_x509_buf *actual = &cert->pk_raw;
	if (!expected->p || !actual->p || !expected->len || expected->len != actual->len ||
	    memcmp(expected->p, actual->p, expected->len) != 0) {
		*flags |= MBEDTLS_X509_BADCERT_OTHER;
		return MBEDTLS_ERR_X509_CERT_VERIFY_FAILED;
	}
	pin->matched = 1;
	/* The existing pairing key is the identity, not a DNS name or public CA. */
	*flags = 0;
	return 0;
}

'''+s[loc:]
    start=s.index('#elif defined(HAVE_MBEDTLS)\n\tkey_data_t root_cert',s.index('idevice_error_t idevice_connection_enable_ssl'))
    end=s.index('#endif\n\treturn ret;',start)
    s=s[:start]+'''#elif defined(HAVE_MBEDTLS)
	key_data_t root_cert = { NULL, 0 }, root_privkey = { NULL, 0 }, device_cert = { NULL, 0 };
	const int usb_lockdown = connection->type == CONNECTION_USBMUXD && connection->port == 62078;
	struct lockdown_peer_pin pin = { 0 };
	int previous_issuer_mode = 0;
	int rc;
	ssl_data_t ssl_data_loc = calloc(1, sizeof(struct ssl_data_private));

	pair_record_import_crt_with_name(pair_record, USERPREF_ROOT_CERTIFICATE_KEY, &root_cert);
	pair_record_import_key_with_name(pair_record, USERPREF_ROOT_PRIVATE_KEY_KEY, &root_privkey);
	if (usb_lockdown)
		pair_record_import_crt_with_name(pair_record, USERPREF_DEVICE_CERTIFICATE_KEY, &device_cert);
	plist_free(pair_record);
	if (!ssl_data_loc)
		goto mbed_done;

	mbedtls_ssl_init(&ssl_data_loc->ctx);
	mbedtls_ssl_config_init(&ssl_data_loc->config);
	mbedtls_entropy_init(&ssl_data_loc->entropy);
	mbedtls_ctr_drbg_init(&ssl_data_loc->ctr_drbg);
	mbedtls_x509_crt_init(&ssl_data_loc->certificate);
	mbedtls_x509_crt_init(&pin.paired);
	mbedtls_pk_init(&ssl_data_loc->root_privkey);
	if (!root_cert.data || !root_privkey.data ||
	    (usb_lockdown && !device_cert.data))
		goto mbed_cleanup;

	rc = mbedtls_ctr_drbg_seed(&ssl_data_loc->ctr_drbg, mbedtls_entropy_func, &ssl_data_loc->entropy, NULL, 0);
	if (rc != 0)
		goto mbed_cleanup;
	rc = mbedtls_ssl_config_defaults(&ssl_data_loc->config, MBEDTLS_SSL_IS_CLIENT,
	                                 MBEDTLS_SSL_TRANSPORT_STREAM, MBEDTLS_SSL_PRESET_DEFAULT);
	if (rc != 0)
		goto mbed_cleanup;
	mbedtls_ssl_conf_rng(&ssl_data_loc->config, mbedtls_ctr_drbg_random, &ssl_data_loc->ctr_drbg);
	mbedtls_ssl_conf_dbg(&ssl_data_loc->config, _mbedtls_log_cb, NULL);
	if (usb_lockdown) {
		mbedtls_ssl_conf_authmode(&ssl_data_loc->config, MBEDTLS_SSL_VERIFY_REQUIRED);
		mbedtls_ssl_conf_verify(&ssl_data_loc->config, verify_lockdown_peer, &pin);
		previous_issuer_mode = ipa_x509_allow_empty_issuer(1);
	} else {
		mbedtls_ssl_conf_verify(&ssl_data_loc->config, cert_verify_cb, NULL);
	}

	if (mbedtls_x509_crt_parse(&ssl_data_loc->certificate, root_cert.data, root_cert.size) != 0 ||
	    (usb_lockdown && mbedtls_x509_crt_parse(&pin.paired, device_cert.data, device_cert.size) != 0))
		goto mbed_cleanup;
	mbedtls_ssl_conf_ca_chain(&ssl_data_loc->config, &ssl_data_loc->certificate, NULL);
#if MBEDTLS_VERSION_NUMBER >= 0x03000000
	rc = mbedtls_pk_parse_key(&ssl_data_loc->root_privkey, root_privkey.data, root_privkey.size,
	                          NULL, 0, mbedtls_ctr_drbg_random, &ssl_data_loc->ctr_drbg);
#else
	rc = mbedtls_pk_parse_key(&ssl_data_loc->root_privkey, root_privkey.data, root_privkey.size, NULL, 0);
#endif
	if (rc != 0 ||
	    mbedtls_ssl_conf_own_cert(&ssl_data_loc->config, &ssl_data_loc->certificate, &ssl_data_loc->root_privkey) != 0 ||
	    mbedtls_ssl_setup(&ssl_data_loc->ctx, &ssl_data_loc->config) != 0)
		goto mbed_cleanup;
	if (usb_lockdown && mbedtls_ssl_set_hostname(&ssl_data_loc->ctx, NULL) != 0)
		goto mbed_cleanup;
	mbedtls_ssl_set_bio(&ssl_data_loc->ctx, connection, (mbedtls_ssl_send_t*)&internal_ssl_write,
	                    (mbedtls_ssl_recv_t*)&internal_ssl_read, NULL);
	do {
		rc = mbedtls_ssl_handshake(&ssl_data_loc->ctx);
	} while (rc == MBEDTLS_ERR_SSL_WANT_READ || rc == MBEDTLS_ERR_SSL_WANT_WRITE);
	if (rc == 0 && (!usb_lockdown || pin.matched)) {
		/* The callback context is stack-owned and only used during this handshake. */
		if (usb_lockdown)
			mbedtls_ssl_conf_verify(&ssl_data_loc->config, NULL, NULL);
		connection->ssl_data = ssl_data_loc;
		ret = IDEVICE_E_SUCCESS;
	}

mbed_cleanup:
	if (usb_lockdown)
		ipa_x509_allow_empty_issuer(previous_issuer_mode);
	mbedtls_x509_crt_free(&pin.paired);
	if (ret != IDEVICE_E_SUCCESS) {
		internal_ssl_cleanup(ssl_data_loc);
		free(ssl_data_loc);
	}
mbed_done:
	free(root_cert.data);
	if (root_privkey.data)
		mbedtls_platform_zeroize(root_privkey.data, root_privkey.size);
	free(root_privkey.data);
	free(device_cert.data);
'''+s[end:]
    s=s.replace('static int _mbedtls_f_rng(void* p_rng, unsigned char* buf, size_t len)\n{\n\tmemset(buf, 4, len);\n\treturn 0;\n}\n','')
    return s
patch('libimobiledevice', [('src/idevice.h', lambda s:s.replace('enum idevice_connection_type type;','enum idevice_connection_type type;\n\tuint16_t port;',1)),('src/idevice.c',idevice)])
