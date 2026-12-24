import js from '@eslint/js';
import hooks from 'eslint-plugin-react-hooks';
import globals from 'globals';

export default [
  { ignores: ['build'] },
  js.configs.recommended,
  { files: ['src/**/*.{js,jsx}'], plugins: { 'react-hooks': hooks },
    languageOptions: { globals: globals.browser, parserOptions: { ecmaFeatures: { jsx: true } } },
    rules: { 'react-hooks/rules-of-hooks': 'error', 'react-hooks/exhaustive-deps': 'warn', 'no-unused-vars': ['error', { ignoreRestSiblings: true, varsIgnorePattern: '^_', argsIgnorePattern: '^_', destructuredArrayIgnorePattern: '^_' }] } },
  { files: ['src/**/*.test.{js,jsx}', 'src/setupTests.js'], languageOptions: { globals: { ...globals.vitest, ...globals.node } } },
  { files: ['public/service-worker.js'], languageOptions: { globals: globals.serviceworker } },
];
