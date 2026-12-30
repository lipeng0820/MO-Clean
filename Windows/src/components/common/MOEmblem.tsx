import React, { useEffect, useState } from 'react';

interface MOEmblemProps {
  size?: number;
  interactive?: boolean;
}

/**
 * Spatial Liquid Glass MO Visor Emblem (1:1 parity with macOS MOEmblem)
 * Gently blinks periodically; when interactive is false (sidebar), stays clean and non-distracting.
 */
export const MOEmblem: React.FC<MOEmblemProps> = ({ size = 34, interactive = false }) => {
  const [blinking, setBlinking] = useState(false);

  useEffect(() => {
    const id = setInterval(() => {
      setBlinking(true);
      const t = setTimeout(() => setBlinking(false), 160);
      return () => clearTimeout(t);
    }, 5200);
    return () => clearInterval(id);
  }, []);

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 64 64"
      fill="none"
      role="img"
      aria-label="MO-Clean Emblem"
      style={{ flexShrink: 0, cursor: interactive ? 'pointer' : 'default' }}
      onClick={() => {
        if (!interactive) return;
        setBlinking(true);
        setTimeout(() => setBlinking(false), 180);
      }}
    >
      <defs>
        <linearGradient id="moBodyGrad" x1="6" y1="6" x2="58" y2="58" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#26C89B" />
          <stop offset="55%" stopColor="#1B9CE5" />
          <stop offset="100%" stopColor="#143A6B" />
        </linearGradient>
        <linearGradient id="moVisorGrad" x1="14" y1="22" x2="50" y2="44" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#0A1220" />
          <stop offset="100%" stopColor="#17243A" />
        </linearGradient>
      </defs>
      <rect x="4" y="4" width="56" height="56" rx="16" fill="url(#moBodyGrad)" />
      <rect x="4.75" y="4.75" width="54.5" height="54.5" rx="15.25" stroke="rgba(255,255,255,0.28)" strokeWidth="1.5" />
      <rect x="11" y="21" width="42" height="22" rx="11" fill="url(#moVisorGrad)" stroke="rgba(255,255,255,0.16)" strokeWidth="1.2" />
      <rect
        x="20"
        y={blinking ? 31 : 27}
        width="7.5"
        height={blinking ? 2.2 : 10}
        rx="3.75"
        fill="#F8CE46"
        style={{ transition: 'all 110ms ease' }}
      />
      <rect
        x="36.5"
        y={blinking ? 31 : 27}
        width="7.5"
        height={blinking ? 2.2 : 10}
        rx="3.75"
        fill="#F8CE46"
        style={{ transition: 'all 110ms ease' }}
      />
      <circle cx="32" cy="12" r="3" fill="#FF6B57" />
    </svg>
  );
};
