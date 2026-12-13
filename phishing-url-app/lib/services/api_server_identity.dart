const apiLabCertificate = String.fromEnvironment('LINKSHIELD_CA_BASE64');
const apiServerName = String.fromEnvironment('LINKSHIELD_SERVER_NAME');
const useDirectServer = apiLabCertificate != '' && apiServerName != '';
