const apiBase = String.fromEnvironment(
  'API',
  defaultValue: 'http://localhost:8000',
);

const aspectRatios = <String, double>{
  '9:16': 9 / 16,
  '1:1': 1.0,
  '16:9': 16 / 9,
};
