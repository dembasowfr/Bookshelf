import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import fs from 'fs';
import path from 'path';
import {defineConfig, Plugin} from 'vite';

const ROOT_DIR = import.meta.dirname;
const FRONTEND_SRC = path.resolve(ROOT_DIR, 'frontend/src');
const FRONTEND_ASSETS_DIR = path.resolve(FRONTEND_SRC, 'shared/assets');

function missingFrontendAssetFallback(): Plugin {
  const PREFIX = '\0missing-asset:';
  return {
    name: 'missing-frontend-asset-fallback',
    enforce: 'pre',
    resolveId(source) {
      if (!/\.(png|jpe?g|gif|svg|webp)$/i.test(source)) {
        return null;
      }
      let candidate: string | null = null;
      if (source.startsWith('src/shared/assets/')) {
        candidate = path.resolve(FRONTEND_SRC, source.slice('src/'.length));
      } else if (source.startsWith(FRONTEND_ASSETS_DIR)) {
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

export default defineConfig(() => {
  return {
    plugins: [
      missingFrontendAssetFallback(),
      react(),
      tailwindcss(),
      // Copies src/assets into dist/ so root-relative URLs like
      // "/src/assets/images/..." (e.g. generate_image output) still resolve
      // in production builds. Do not remove.
      {
        name: 'copy-unbundled-src-assets',
        apply: 'build',
        closeBundle(error?: Error): void {
          if (error) {
            return;
          }
          const distDir = path.resolve(ROOT_DIR, 'dist');
          const srcAssets = path.resolve(ROOT_DIR, 'src/assets');
          const distAssets = path.resolve(distDir, 'src/assets');
          if (fs.existsSync(distDir) && fs.existsSync(srcAssets)) {
            fs.cpSync(srcAssets, distAssets, {recursive: true, force: true});
          }
        },
      },
    ],
    // Pre-bundle pre-installed React hook libraries at boot so lazy discovery
    // with HMR disabled cannot split React across mismatched .vite/deps hashes.
    optimizeDeps: {
      include: [
        'react',
        'react-dom',
        'react-dom/client',
        '@chakra-ui/react',
        '@chakra-ui/icons',
        '@emotion/react',
        '@emotion/styled',
        'framer-motion',
        'react-router-dom',
        'zustand',
      ],
    },
    resolve: {
      dedupe: ['react', 'react-dom'],
      alias: {
        '@': path.resolve(ROOT_DIR, '.'),
        src: FRONTEND_SRC,
      },
    },
    server: {
      // HMR is disabled in AI Studio via DISABLE_HMR env var.
      // Do not modify—file watching is disabled to prevent flickering during agent edits.
      hmr: process.env.DISABLE_HMR !== 'true',
      // Disable file watching when DISABLE_HMR is true to save CPU during agent edits.
      watch: process.env.DISABLE_HMR === 'true' ? null : {},
    },
  };
});
