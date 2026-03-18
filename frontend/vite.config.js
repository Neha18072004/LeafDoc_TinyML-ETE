import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig({
  plugins: [react()],
  // Runs the React development server on localhost:3000
  // Note: CORS is configured on the FastAPI backend (backend.py), not here in Vite,
  // to allow requests directly from this frontend origin (http://localhost:3000).
  server: {
    port: 3000
  }
})
