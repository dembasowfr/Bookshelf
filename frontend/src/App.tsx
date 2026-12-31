import { useEffect } from 'react';
import { RouterProvider } from 'react-router-dom';
import router from './routes/router';
import { useAuthStore, useUserStore } from './flux/store';
import * as API from './api';
import { useDisclosure } from '@chakra-ui/react';
import Loading from './components/Preloader/Loading';

function App() {
  const { setIsAuthenticated } = useAuthStore();
  const { setUser, setInitialUser } = useUserStore();
  const { isOpen, onOpen, onClose } = useDisclosure();

  useEffect(() => {
    const fetchUser = async () => {
      onOpen();
      try {
        const { data } = await API.authAPI.fetchUser();

        if (data) {
          const { data: profile } = await API.userAPI.getMe();
          setUser(profile);
          setIsAuthenticated(true);
        } else {
          setInitialUser();
          setIsAuthenticated(false);
        }
      } catch (error) {
        setInitialUser();
        setIsAuthenticated(false);
      } finally {
        onClose();
      }
    };

    fetchUser();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  if (isOpen) return <Loading />;
  return <RouterProvider router={router} />;
}

export default App;
