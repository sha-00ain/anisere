import React from 'react';
import { MainShell } from './components/MainShell';
import { TvNavigation } from './components/TvNavigation';
import { AppProvider } from './context/AppContext';

export default function App() {
  return (
    <AppProvider>
      <TvNavigation />
      <MainShell />
    </AppProvider>
  );
}
