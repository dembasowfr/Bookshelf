import React from 'react';
import ReactDOM from 'react-dom/client';
import { GoogleOAuthProvider } from '@react-oauth/google';
import { ChakraProvider } from '@chakra-ui/react';
import App from './App.tsx';
import theme from './shared/themes';
import {
  getGoogleClientId,
  isGoogleAuthEnabled,
} from './shared/utils/auth';
import './index.css';

const appTree = (
  <ChakraProvider theme={theme}>
    <App />
  </ChakraProvider>
);

ReactDOM.createRoot(document.getElementById('root') as HTMLElement).render(
  <React.StrictMode>
    {isGoogleAuthEnabled() ? (
      <GoogleOAuthProvider clientId={getGoogleClientId()}>
        {appTree}
      </GoogleOAuthProvider>
    ) : (
      appTree
    )}
  </React.StrictMode>
);
