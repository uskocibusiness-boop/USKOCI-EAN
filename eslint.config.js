// Expo SDK 57 flat configuration; static analysis only.
const { defineConfig } = require('eslint/config');
const expoConfig = require('eslint-config-expo/flat');

module.exports = defineConfig([
  expoConfig,
  {
    ignores: [
      '**/node_modules/**',
      '.expo/**',
      'dist/**',
      'artifacts/**',
      'android/**',
      'ios/**',
      'vendor/**',
      'supabase/**',
    ],
  },
]);
