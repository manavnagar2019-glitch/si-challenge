export default function App() {
  return (
    <main className="loading-screen">
      <div className="ambient-glow ambient-glow--one h-[340px]" />
      <div className="ambient-glow ambient-glow--two" />

      <section className="loader-card h-[540px]" aria-label="Spot It is loading" aria-live="polite">
        <div className="wall-detail wall-detail--top" />
        <div className="wall-detail wall-detail--bottom" />

        <div className="status-row">
          <div className="brand-chip">
            <span className="brand-dot" />
            URBAN DISCOVERY
          </div>
          <span className="status-copy">LOADING</span>
        </div>

        <div className="artwork">
          <div className="wordmark" aria-label="spot it">
            <svg
              className="graffiti-mark"
              viewBox="0 0 700 150"
              aria-hidden="true"
              preserveAspectRatio="none"
            >
              <defs>
                <filter id="spray-rough" x="-12%" y="-30%" width="124%" height="160%">
                  <feTurbulence
                    baseFrequency="0.018 0.11"
                    numOctaves="3"
                    seed="12"
                    result="noise"
                  />
                  <feDisplacementMap in="SourceGraphic" in2="noise" scale="7" />
                </filter>
                <linearGradient id="paint-one" x1="0" x2="1">
                  <stop offset="0" stopColor="#711540" />
                  <stop offset="0.5" stopColor="#c52b5c" />
                  <stop offset="1" stopColor="#711540" />
                </linearGradient>
                <linearGradient id="paint-two" x1="0" x2="1">
                  <stop offset="0" stopColor="#172d61" />
                  <stop offset="0.5" stopColor="#285da7" />
                  <stop offset="1" stopColor="#13254f" />
                </linearGradient>
              </defs>

              <g className="paint-splotches" filter="url(#spray-rough)">
                <path
                  className="paint-splotch paint-splotch--dark"
                  d="M54 88c26-46 79-61 128-39 40-38 105-32 137 2 42-35 106-31 140 1 44-29 107-14 132 22 42-4 68 17 65 43-83 12-169 7-252 5-108-3-218 13-323-2-29-4-42-16-27-32Z"
                />
                <path
                  className="paint-splotch paint-splotch--pink"
                  d="M73 65c69-31 120 26 180-3 68-32 132 17 197-5 51-18 99-5 135 27-33 31-88 22-132 24-79 3-155-6-234 5-58 8-121 8-164-25Z"
                />
                <path
                  className="paint-splotch paint-splotch--blue"
                  d="M112 101c53-38 105-4 158-19 72-21 119 28 181 3 66-27 122 2 159 30-72 20-147 5-219 10-97 7-196 18-279-24Z"
                />
                <path
                  className="paint-splotch paint-splotch--rust"
                  d="M155 43c44-16 74 7 108 26 34 18 73-29 113-17 31 9 46 35 78 38 39 4 58-28 94-22-35 37-94 38-143 33-88-9-165 9-250-8-24-5-25-40 0-50Z"
                />
              </g>

              <path
                className="paint-drips"
                d="M128 105v30c0 8 10 8 10 0v-18M224 108v22c0 12 12 12 12 0v-8M372 111v31c0 9 11 9 11 0v-17M515 104v28c0 11 12 11 12 0v-16"
              />

              <g className="spray-specks">
                <circle cx="55" cy="54" r="3" />
                <circle cx="79" cy="126" r="2" />
                <circle cx="98" cy="35" r="4" />
                <circle cx="146" cy="20" r="2" />
                <circle cx="190" cy="132" r="4" />
                <circle cx="247" cy="25" r="3" />
                <circle cx="295" cy="130" r="2" />
                <circle cx="338" cy="20" r="4" />
                <circle cx="416" cy="133" r="3" />
                <circle cx="468" cy="24" r="2" />
                <circle cx="558" cy="30" r="4" />
                <circle cx="610" cy="132" r="3" />
                <circle cx="651" cy="87" r="4" />
                <circle cx="676" cy="52" r="2" />
              </g>
            </svg>
            <span className="wordmark-clean" aria-hidden="true">
              <span className="logo-letter logo-letter--1">s</span>
              <span className="logo-letter logo-letter--2">p</span>
              <span className="logo-letter logo-letter--3">o</span>
              <span className="logo-letter logo-letter--4">t</span>
              <span className="logo-gap"> </span>
              <span className="logo-letter logo-letter--5">i</span>
              <span className="logo-letter logo-letter--6">t</span>
              <span className="logo-dot" />
            </span>
            <span className="clean-sheen" aria-hidden="true" />
            <span className="street-eraser" aria-hidden="true">
              <span className="street-eraser__sleeve" />
              <span className="street-eraser__label">CLEAN</span>
              <span className="eraser-spark eraser-spark--one" />
              <span className="eraser-spark eraser-spark--two" />
              <span className="eraser-spark eraser-spark--three" />
            </span>
          </div>

          <p className="loading-message">
            <span className="message-clean">Wiping the slate clean</span>
            <span className="loading-dots" aria-hidden="true">
              <i />
              <i />
              <i />
            </span>
          </p>
        </div>

        <div className="progress-wrap">
          <div className="progress-meta">
            <span>Finding the good stuff</span>
            <span className="progress-count">100%</span>
          </div>
          <div className="progress-track" role="progressbar" aria-label="Loading progress">
            <span className="progress-fill" />
          </div>
        </div>
      </section>

      <p className="footer-note">
        <span />
        SEE THE CITY DIFFERENTLY
        <span />
      </p>
    </main>
  );
}
