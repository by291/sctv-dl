import './styles/tokens.css';
import './styles/reset.css';

import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';

import { App } from './app/App.js';

const rootElement = document.getElementById('root');

if (!rootElement) {
  throw new Error('Missing #root container element in index.html');
}

createRoot(rootElement).render(
  <StrictMode>
    <App />
  </StrictMode>,
);
