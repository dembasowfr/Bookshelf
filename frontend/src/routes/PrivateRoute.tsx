import { ReactElement } from 'react';
import { Navigate } from 'react-router-dom';
import { useAuthStore } from 'src/flux/store';

const PrivateRoute = ({ children }: { children: ReactElement }) => {
  const { isAuthenticated } = useAuthStore();

  if (!isAuthenticated) {
    return <Navigate to="/" />;
  }

  return children;
};

export default PrivateRoute;

