import { defineConfig, Plugin } from 'vite';
import react from '@vitejs/plugin-react';
import * as fs from 'fs';
import * as path from 'path';

const SRC_DIR = path.resolve(__dirname, './src');
const ASSETS_DIR = path.resolve(SRC_DIR, 'shared/assets');

function missingAssetFallback(): Plugin {
  const PREFIX = '\0missing-asset:';
  return {
    name: 'missing-asset-fallback',
    enforce: 'pre',
    resolveId(source) {
      if (!/\.(png|jpe?g|gif|svg|webp)$/i.test(source)) {
        return null;
      }
      let candidate: string | null = null;
      if (source.startsWith('src/shared/assets/')) {
        candidate = path.resolve(SRC_DIR, source.slice('src/'.length));
      } else if (source.startsWith(ASSETS_DIR)) {
        candidate = source;
      }
      if (candidate && !fs.existsSync(candidate)) {
        return `${PREFIX}${candidate}`;
      }
      return null;
    },
    load(id) {
      if (id.startsWith(PREFIX)) {
        return 'export default undefined;';
      }
      return null;
    },
  };
}

// https://vitejs.dev/config/
export default defineConfig({
  envDir: fs.existsSync(path.resolve(__dirname, '.env'))
    ? __dirname
    : path.resolve(__dirname, '..'),
  plugins: [missingAssetFallback(), react()],
  resolve: {
    alias: {
      src: SRC_DIR,
    },
  },
  server: {
    port: 3000,
    strictPort: true,
  },
});
