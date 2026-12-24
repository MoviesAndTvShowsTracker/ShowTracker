import react from '@vitejs/plugin-react';
import { defineConfig } from 'vitest/config';

export default defineConfig({
  plugins: [react()],
  // The names already set on Vercel.
  envPrefix: 'REACT_APP_',
  // The server only lets port 3000 in.
  server: { port: 3000, strictPort: true },
  // vercel.json keeps /static for a year.
  build: {
    outDir: 'build',
    assetsDir: 'static',
    // Libraries change rarely, so a new version of the app re-downloads only the app.
    rolldownOptions: { output: { codeSplitting: { groups: [{ name: 'vendor', test: /node_modules/ }] } } },
  },
  test: { environment: 'jsdom', globals: true, setupFiles: './src/setupTests.js' },
});
