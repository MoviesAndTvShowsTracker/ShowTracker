import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import './house/house.css';
import App from './App';

createRoot(document.getElementById('root')).render(<StrictMode><App /></StrictMode>);

if (import.meta.env.PROD && 'serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('/service-worker.js').catch((err) => console.error('Offline copy', err));
  });
}
