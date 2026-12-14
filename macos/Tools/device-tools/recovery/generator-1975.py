import difflib,hashlib,json,sys
from pathlib import Path
p,w=map(Path,sys.argv[1:])
src=w/'arm-fixed/src'
def diff(a,b,rel):
 return ''.join(difflib.unified_diff(a.splitlines(True),b.splitlines(True),'a/'+rel,'b/'+rel))
patch=p/'patches/mbedtls.patch'
old=src/'mbedtls'
rel='include/mbedtls/x509_crt.h'
s=(old/rel).read_text()
new=s.replace('extern "C" {\n#endif','extern "C" {\n#endif\n\n/* IPA Manager USB lockdown compatibility, scoped to the calling thread. */\nint ipa_x509_allow_empty_issuer(int enabled);',1)
content=diff(s,new,rel)
rel='library/x509_crt.c'
s=(old/rel).read_text()
b=(w/'arm-tls/src/mbedtls'/rel).read_text()
i=b.index('static _Thread_local')
j=b.index('#if defined(MBEDTLS_X509_CRT_PARSE_C)',i)
body=b[i:j].strip()+'\n'
b=b[:i]+b[j:]
b=b.replace('#include <string.h>', '#include <string.h>\n\n'+body,1)
patch.write_text(content+diff(s,b,rel))
patch=p/'patches/libimobiledevice.patch'
content=''
for rel in ('src/idevice.h','src/idevice.c'):
 a=(src/'libimobiledevice'/rel).read_text()
 b=(w/'arm-tls/src/libimobiledevice'/rel).read_text()
 if rel.endswith('.c'):
  b=b.replace('#include <mbedtls/debug.h>', '#include <mbedtls/debug.h>\n#include <mbedtls/platform_util.h>',1)
  b=b.replace('int previous_issuer_mode = 0;', 'int previous_issuer_mode = -1;',1)
  b=b.replace('if (usb_lockdown)\n\t\tipa_x509_allow_empty_issuer(previous_issuer_mode);','if (previous_issuer_mode >= 0)\n\t\tipa_x509_allow_empty_issuer(previous_issuer_mode);',1)
  b=b.replace('mbedtls_ssl_conf_authmode(&ssl_data_loc->config, MBEDTLS_SSL_VERIFY_REQUIRED);','''mbedtls_ssl_conf_authmode(&ssl_data_loc->config, MBEDTLS_SSL_VERIFY_REQUIRED);
#if defined(MBEDTLS_SSL_RENEGOTIATION)
		mbedtls_ssl_conf_renegotiation(&ssl_data_loc->config, MBEDTLS_SSL_RENEGOTIATION_DISABLED);
#endif''',1)
 content+=diff(a,b,rel)
patch.write_text(content)
f=p/'sources.json'; d=json.loads(f.read_text())
for n in ('mbedtls','libimobiledevice'): d[n]['patch_sha256']=hashlib.sha256((p/'patches'/(n+'.patch')).read_bytes()).hexdigest()
f.write_text(json.dumps(d,indent=2)+'\n')
