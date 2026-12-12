import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vitest/config'

export default defineConfig({
  resolve: {
    // package.json "imports" maps #/* to dist/*, which does not exist while testing
    alias: [
      {
        find: /^#\//,
        replacement: fileURLToPath(new URL('src/', import.meta.url))
      }
    ]
  },
  test: {
    environment: 'node',
    include: ['src/**/*.test.ts']
  }
})
