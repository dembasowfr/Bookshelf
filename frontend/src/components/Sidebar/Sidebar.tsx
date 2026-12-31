import { FormEvent, useState } from 'react';
import {
  Accordion,
  AccordionButton,
  AccordionIcon,
  AccordionItem,
  AccordionPanel,
  Box,
  Button,
  Card,
  FormControl,
  FormLabel,
  Image,
  Input,
  Link,
  Text,
  VStack,
  useDisclosure,
} from '@chakra-ui/react';
import axios from 'axios';
import { Link as ReachLink, useNavigate } from 'react-router-dom';
import { CredentialResponse, GoogleLogin } from '@react-oauth/google';
import logo from 'src/shared/assets/images/ohara_l.png';
import { useUserStore } from 'src/flux/store/user.store';
import { useAuthStore } from 'src/flux/store';
import * as API from 'src/api';
import { setAuthToken } from 'src/api';
import Loading from '../Preloader/Loading';
import { PAGE_PATH } from 'src/shared/constants';
import ProfileAvatar from '../Avatar/ProfileAvatar';
import { isGoogleAuthEnabled } from 'src/shared/utils/auth';

const Sidebar = ({ isOpen }: { isOpen: boolean }) => {
  const navigate = useNavigate();
  const { user, setUser, setInitialUser } = useUserStore();
  const { isAuthenticated, setIsAuthenticated } = useAuthStore();
  const {
    isOpen: isLoading,
    onOpen: onLoading,
    onClose: onLoaded,
  } = useDisclosure();

  const [authMode, setAuthMode] = useState<'signin' | 'signup'>('signin');
  const [firstName, setFirstName] = useState('');
  const [lastName, setLastName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [authError, setAuthError] = useState<string | null>(null);

  const googleEnabled = isGoogleAuthEnabled();

  const completeSignIn = async (accessToken: string) => {
    setAuthToken(accessToken);
    const { data: profile } = await API.userAPI.getMe();
    setUser(profile);
    setIsAuthenticated(true);
    setPassword('');
    setAuthError(null);
  };

  const onEmailAuthSubmit = async (e: FormEvent) => {
    e.preventDefault();
    setAuthError(null);
    onLoading();
    try {
      const { data } =
        authMode === 'signup'
          ? await API.authAPI.signUp({
              firstName: firstName.trim(),
              lastName: lastName.trim(),
              email: email.trim(),
              password,
            })
          : await API.authAPI.signIn({
              email: email.trim(),
              password,
            });
      await completeSignIn(data.access_token);
    } catch (error) {
      setAuthToken(null);
      setInitialUser();
      setIsAuthenticated(false);
      if (axios.isAxiosError(error)) {
        if (!error.response) {
          setAuthError(
            'Cannot reach the API server. Start the backend on port 5001 (docker compose up --build or ./start.sh / .\\start.ps1) and try again.'
          );
        } else {
          const msg = error.response.data?.message;
          setAuthError(
            Array.isArray(msg)
              ? msg.join(', ')
              : msg ||
                  (authMode === 'signup'
                    ? 'Unable to create account. Please check your details and try again.'
                    : 'Unable to sign in. Check your credentials and try again.')
          );
        }
      } else {
        setAuthError(
          authMode === 'signup'
            ? 'Unable to create account right now.'
            : 'Unable to sign in right now.'
        );
      }
    } finally {
      onLoaded();
    }
  };

  const onLoginSuccess = async (credentialResponse: CredentialResponse) => {
    onLoading();
    const { credential } = credentialResponse;
    try {
      if (!credential) throw new Error('error');

      setAuthToken(credential);
      const { data } = await API.authAPI.login();
      await completeSignIn(data.access_token);
    } catch (error) {
      setAuthToken(null);
      setInitialUser();
      setIsAuthenticated(false);
    } finally {
      onLoaded();
    }
  };

  const onLogout = async () => {
    try {
      await API.authAPI.logout();
    } catch {
      // Ignore network errors during logout
    }
    setAuthToken(null);
    setInitialUser();
    setIsAuthenticated(false);
    navigate(PAGE_PATH.MAIN);
  };

  if (isLoading) return <Loading message="loading user..." />;

  return (
    <VStack
      h="100vh"
      p={8}
      gap={8}
      display={isOpen ? 'flex' : 'none'}
      transition={'all ease 0.3s'}
    >
      <Link as={ReachLink} to={PAGE_PATH.MAIN}>
        <Image w="48" src={logo} />
      </Link>

      {isAuthenticated ? (
        <>
          <Link as={ReachLink} to={PAGE_PATH.PROFILE}>
            <Card
              p="6"
              width="100%"
              alignItems="center"
              justifyContent="center"
              bg="blackAlpha.300"
              transition="all 0.2s ease-in-out"
              _hover={{
                bg: 'blackAlpha.500',
              }}
            >
              <ProfileAvatar
                size="xl"
                name={`${user.firstName} ${user.lastName}`}
                src={user.profileImgUrl}
                expression={user.expression}
              />
              <Text
                mt="4"
                as="h3"
                fontSize="lg"
                fontWeight="bold"
              >{`${user.firstName} ${user.lastName}`}</Text>
              <Text
                fontSize="sm"
                fontWeight="semibold"
              >{`${user.totalForks} Fork`}</Text>
            </Card>
          </Link>
          <Box w="100%" flexGrow={1} overflow={'auto'}>
            <Accordion allowToggle width="100%">
              <AccordionItem>
                <h2>
                  <AccordionButton>
                    <Box as="span" flex="1" textAlign="left">
                      Public Bookshelf
                    </Box>
                    <AccordionIcon />
                  </AccordionButton>
                </h2>
                <AccordionPanel pb={4}>
                  {user?.bookshelves?.public ? (
                    user?.bookshelves?.public?.map((bookshelf) => (
                      <Text key={bookshelf.id}>
                        <Link
                          as={ReachLink}
                          to={PAGE_PATH.USER_BOOKSHELF(bookshelf.id)}
                        >
                          {bookshelf.name}
                        </Link>
                      </Text>
                    ))
                  ) : (
                    <Text>Empty</Text>
                  )}
                </AccordionPanel>
              </AccordionItem>
              <AccordionItem>
                <h2>
                  <AccordionButton>
                    <Box as="span" flex="1" textAlign="left">
                      Private Bookshelf
                    </Box>
                    <AccordionIcon />
                  </AccordionButton>
                </h2>
                <AccordionPanel pb={4}>
                  {user?.bookshelves?.private ? (
                    user?.bookshelves?.private?.map((bookshelf) => (
                      <Text key={bookshelf.id}>
                        <Link
                          as={ReachLink}
                          to={PAGE_PATH.USER_BOOKSHELF(bookshelf.id)}
                        >
                          {bookshelf.name}
                        </Link>
                      </Text>
                    ))
                  ) : (
                    <Text>Empty</Text>
                  )}
                </AccordionPanel>
              </AccordionItem>
              <AccordionItem>
                <h2>
                  <AccordionButton>
                    <Box as="span" flex="1" textAlign="left">
                      Forked Bookshelf
                    </Box>
                    <AccordionIcon />
                  </AccordionButton>
                </h2>
                <AccordionPanel pb={4}>
                  {user?.forkedshelves?.length ? (
                    user.forkedshelves.map((forkedshelf) => (
                      <Text
                        key={forkedshelf.id}
                        _hover={{
                          background: 'gray.900',
                        }}
                      >
                        <Link
                          as={ReachLink}
                          to={PAGE_PATH.BOOKSHELF(forkedshelf.bookshelfId)}
                        >
                          {forkedshelf?.bookshelf?.name}
                        </Link>
                      </Text>
                    ))
                  ) : (
                    <Text>Empty</Text>
                  )}
                </AccordionPanel>
              </AccordionItem>
            </Accordion>
          </Box>
          <Button onClick={onLogout} colorScheme="red">
            logout
          </Button>
        </>
      ) : (
        <VStack
          as="form"
          onSubmit={onEmailAuthSubmit}
          spacing={3}
          w="100%"
          align="stretch"
        >
          <Text fontWeight="bold" textAlign="center">
            {authMode === 'signin' ? 'Sign In' : 'Create Account'}
          </Text>

          {authMode === 'signup' && (
            <>
              <FormControl isRequired>
                <FormLabel fontSize="xs" mb={1}>
                  First name
                </FormLabel>
                <Input
                  size="sm"
                  value={firstName}
                  onChange={(e) => setFirstName(e.target.value)}
                  placeholder="First name"
                />
              </FormControl>
              <FormControl isRequired>
                <FormLabel fontSize="xs" mb={1}>
                  Last name
                </FormLabel>
                <Input
                  size="sm"
                  value={lastName}
                  onChange={(e) => setLastName(e.target.value)}
                  placeholder="Last name"
                />
              </FormControl>
            </>
          )}

          <FormControl isRequired>
            <FormLabel fontSize="xs" mb={1}>
              Email
            </FormLabel>
            <Input
              size="sm"
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="demo@bookshelf.local"
            />
          </FormControl>

          <FormControl isRequired>
            <FormLabel fontSize="xs" mb={1}>
              Password
            </FormLabel>
            <Input
              size="sm"
              type="password"
              minLength={authMode === 'signup' ? 8 : 1}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder="Password"
            />
          </FormControl>

          {authError && (
            <Text fontSize="xs" color="red.300" textAlign="center">
              {authError}
            </Text>
          )}

          <Button type="submit" colorScheme="teal" size="sm" w="100%">
            {authMode === 'signin' ? 'Sign In' : 'Sign Up'}
          </Button>

          <Button
            variant="link"
            size="xs"
            onClick={() => {
              setAuthMode(authMode === 'signin' ? 'signup' : 'signin');
              setAuthError(null);
            }}
          >
            {authMode === 'signin'
              ? 'Need an account? Sign up'
              : 'Already have an account? Sign in'}
          </Button>

          {googleEnabled && (
            <Box pt={2}>
              <GoogleLogin onSuccess={onLoginSuccess} onError={onLogout} />
            </Box>
          )}
        </VStack>
      )}
    </VStack>
  );
};

export default Sidebar;
