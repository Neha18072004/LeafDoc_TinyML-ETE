import { useState } from 'react'
import { createRoot } from 'react-dom/client'
import { StrictMode } from 'react'
import SplashScreen from './SplashScreen'
import App from './App'
import './App.css'

function Root() {
  const [showSplash, setShowSplash] = useState(true)
  return showSplash
    ? <SplashScreen onDone={() => setShowSplash(false)} />
    : <App />
}

createRoot(document.getElementById('root')).render(
  <StrictMode><Root /></StrictMode>
)
