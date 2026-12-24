import { createContext, useContext, useEffect, useState } from 'react';

const KEY = 'marquee-theme';
const GROUND = { light: '#ffffff', dark: '#22080f' };
const night = window.matchMedia('(prefers-color-scheme: dark)');
const ThemeContext = createContext(null);

function stored() {
  const choice = localStorage.getItem(KEY) || localStorage.getItem('showtracker-theme');
  return choice === 'light' || choice === 'dark' ? choice : 'system';
}

/** Day, Night, or whatever the computer is doing. */
export function ThemeProvider({ children }) {
  const [choice, setChoice] = useState(stored);
  const [system, setSystem] = useState(night.matches);
  const theme = choice === 'system' ? (system ? 'dark' : 'light') : choice;

  useEffect(() => {
    const follow = (e) => setSystem(e.matches);
    night.addEventListener('change', follow);
    return () => night.removeEventListener('change', follow);
  }, []);

  useEffect(() => {
    localStorage.setItem(KEY, choice);
    localStorage.removeItem('showtracker-theme');
  }, [choice]);

  useEffect(() => {
    document.documentElement.classList.remove('light', 'dark');
    document.documentElement.classList.add(theme);
    document.querySelector('meta[name="theme-color"]')?.setAttribute('content', GROUND[theme]);
  }, [theme]);

  return <ThemeContext.Provider value={{ theme, choice, setChoice }}>{children}</ThemeContext.Provider>;
}

export const useTheme = () => useContext(ThemeContext);
