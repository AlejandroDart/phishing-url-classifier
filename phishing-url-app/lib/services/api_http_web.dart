import 'package:http/http.dart' as http;

Uri apiRequestUri(Uri endpoint) => endpoint;

http.Client createApiClient({required Uri endpoint}) => http.Client();
