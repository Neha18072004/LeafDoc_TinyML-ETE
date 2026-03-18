import { useState, useEffect, useRef } from 'react';
import './SplashScreen.css';

/* ═══════════════════════════════════════════════════════════════════════════ */
/*  NEURAL NETWORK CANVAS — LIGHT THEME                                       */
/*  Custom React hook that manages an HTML5 canvas drawing an animated        */
/*  "neural network" effect in the background of the splash screen.           */
/* ═══════════════════════════════════════════════════════════════════════════ */
function useNeuralCanvas(canvasRef) {
  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    let animId;
    const startTime = Date.now();

    const dpr = window.devicePixelRatio || 1;
    let cw = window.innerWidth;
    let ch = window.innerHeight;

    const resize = () => {
      cw = window.innerWidth;
      ch = window.innerHeight;
      canvas.width = cw * dpr;
      canvas.height = ch * dpr;
      canvas.style.width = cw + 'px';
      canvas.style.height = ch + 'px';
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    };
    resize();
    window.addEventListener('resize', resize);

    // Generate 28 nodes, sorted left-to-right
    const nodes = Array.from({ length: 28 }, () => ({
      x: Math.random() * cw,
      y: Math.random() * ch,
      lit: false,
      litTime: 0,
      index: 0,
    }));
    nodes.sort((a, b) => a.x - b.x);
    nodes.forEach((n, i) => {
      n.index = i;
      n.litTime = (i / 28) * 1800;
    });

    // Pre-compute edges (within 180px)
    const edges = [];
    for (let i = 0; i < nodes.length; i++) {
      for (let j = i + 1; j < nodes.length; j++) {
        const dx = nodes[i].x - nodes[j].x;
        const dy = nodes[i].y - nodes[j].y;
        const dist = Math.sqrt(dx * dx + dy * dy);
        if (dist < 180) edges.push({ a: i, b: j, dist });
      }
    }

    // Top 5 closest pairs for active connections
    const closestPairs = [...edges].sort((a, b) => a.dist - b.dist).slice(0, 5);

      // Core rendering loop
      function draw() {
        const elapsed = Date.now() - startTime;
        ctx.clearRect(0, 0, cw, ch);
  
        // Phase 1: Lighting up nodes progressively (left to right)
        nodes.forEach(n => {
          if (!n.lit && elapsed >= n.litTime) n.lit = true;
        });
  
        // Flag indicating if all nodes have completed their initial light-up sequence
        const allLit = elapsed > 1800;
  
        // Phase 2: Drawing static connection lines (edges) between lit nodes
        edges.forEach(({ a, b }) => {
          const na = nodes[a];
          const nb = nodes[b];
          if (na.lit && nb.lit) {
            ctx.strokeStyle = 'rgba(74, 140, 42, 0.18)'; // Both lit: Stronger line
            ctx.lineWidth = 0.8;
          } else if (na.lit || nb.lit) {
            ctx.strokeStyle = 'rgba(74, 140, 42, 0.08)'; // One lit: Fainter line
            ctx.lineWidth = 0.5;
          } else {
            return;
          }
          ctx.beginPath();
          ctx.moveTo(na.x, na.y);
          ctx.lineTo(nb.x, nb.y);
          ctx.stroke();
        });
  
        // Phase 3: Active connection edges + animated traveling "signal" dots
        // Starts only after all nodes are lit (allLit === true)
        if (allLit) {
          closestPairs.forEach(({ a, b }) => {
            const na = nodes[a];
            const nb = nodes[b];
            
            // Draw thicker "active" pathway
            ctx.strokeStyle = 'rgba(74, 140, 42, 0.35)';
            ctx.lineWidth = 1.5;
            ctx.beginPath();
            ctx.moveTo(na.x, na.y);
            ctx.lineTo(nb.x, nb.y);
            ctx.stroke();
  
            // Calculate position of traveling dot along the line using time interpolation
            const t = ((elapsed - 1800) / 1200) % 1;
            const px = na.x + (nb.x - na.x) * t;
            const py = na.y + (nb.y - na.y) * t;
            
            // Draw traveling dot
            ctx.beginPath();
            ctx.arc(px, py, 3, 0, Math.PI * 2);
            ctx.fillStyle = '#4a8c2a';
            ctx.fill();
          });
        }
  
        // Phase 4: Drawing the physical nodes (glowing circles)
        nodes.forEach(n => {
        if (!n.lit) return;
        const pulse = 0.4 + 0.25 * Math.sin(Date.now() / 400 + n.index);

        // Glow
        ctx.beginPath();
        ctx.arc(n.x, n.y, 8, 0, Math.PI * 2);
        ctx.fillStyle = 'rgba(74, 140, 42, 0.08)';
        ctx.fill();

        // Core dot
        ctx.beginPath();
        ctx.arc(n.x, n.y, 2.5, 0, Math.PI * 2);
        ctx.fillStyle = `rgba(74, 140, 42, ${pulse})`;
        ctx.fill();
      });

      animId = requestAnimationFrame(draw);
    }

    animId = requestAnimationFrame(draw);

    return () => {
      cancelAnimationFrame(animId);
      window.removeEventListener('resize', resize);
    };
  }, [canvasRef]);
}

/* ═══════════════════════════════════════════════════════════════════════════ */
/*  SPLASH SCREEN                                                              */
/*  A one-time animated intro screen shown when the app first loads.          */
/*  Orchestrates the neural canvas, scanning line, typing text, and fade out. */
/* ═══════════════════════════════════════════════════════════════════════════ */
export default function SplashScreen({ onDone }) {
  const canvasRef = useRef(null);
  
  // Tracks if the splash screen is currently running its final exit fade animation
  const [splashFading, setSplashFading] = useState(false);
  
  // Array tracking which letters of "LeafScan" have lit up (synchronized with CSS scan line)
  const [charActive, setCharActive] = useState(Array(8).fill(false));
  
  // The current string displayed in the "typing" terminal text
  const [statusText, setStatusText] = useState('');
  
  // Controls visibility of the typing text block
  const [showStatus, setShowStatus] = useState(false);
  
  // Controls visibility of the final "✓ Ready" badge
  const [showReady, setShowReady] = useState(false);

  // Mounts the background canvas animation hook
  useNeuralCanvas(canvasRef);

  // Animation Phase 1: Character flash
  // Sequentially lights up the letters of "LeafScan" as the CSS scan line passes over them
  useEffect(() => {
    const timers = "LeafScan".split('').map((_, i) =>
      setTimeout(() => {
        setCharActive(prev => {
          const copy = [...prev];
          copy[i] = true;
          return copy;
        });
      }, 500 + i * 80)
    );
    return () => timers.forEach(clearTimeout);
  }, []);

  // Animation Phase 2: Status typing animation
  // Simulates a terminal typing out "Initializing CNN classifier..."
  useEffect(() => {
    const fullText = 'Initializing CNN classifier...';
    let idx = 0;
    let interval;
    const startDelay = setTimeout(() => {
      setShowStatus(true);
      interval = setInterval(() => {
        idx++;
        setStatusText(fullText.slice(0, idx));
        if (idx >= fullText.length) {
          clearInterval(interval);
          setTimeout(() => setShowReady(true), 200);
        }
      }, 20);
    }, 2000);
    return () => {
      clearTimeout(startDelay);
      if (interval) clearInterval(interval);
    };
  }, []);

  // Animation Phase 3: Exit timers
  // Triggers the CSS fade out at 3.2s, and unmounts the component completely at 3.5s
  useEffect(() => {
    const fadeTimer = setTimeout(() => setSplashFading(true), 3200);
    const doneTimer = setTimeout(() => onDone(), 3500);
    return () => {
      clearTimeout(fadeTimer);
      clearTimeout(doneTimer);
    };
  }, [onDone]);

  const chars = "LeafScan".split('');

  return (
    <div className={`splash ${splashFading ? 'fading' : ''}`}>
      {/* Neural network canvas */}
      <canvas ref={canvasRef} className="splash-canvas" />

      {/* Center content */}
      <div className="splash-center">
        <div className="splash-card">
          <div className="splash-icon">🌿</div>

          <div className="scan-line-area">
            <h1 className="splash-title">
              {chars.map((char, i) => (
                <span
                  key={i}
                  className={`logo-char ${charActive[i] ? 'active' : ''}`}
                >
                  {char}
                </span>
              ))}
            </h1>
            <div className="scan-line" />
          </div>

          <p className="splash-subtitle">Crop Disease Intelligence</p>

          <div className={`splash-status ${showStatus ? 'visible' : ''}`}>
            {statusText}
            {showReady && (
              <span className={`splash-ready ${showReady ? 'visible' : ''}`}>
                {' '}✓ Ready
              </span>
            )}
          </div>

          <div className="splash-dots">
            <span className="dot" />
            <span className="dot" />
            <span className="dot" />
          </div>
        </div>
      </div>
    </div>
  );
}
