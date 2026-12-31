import { ReactElement } from 'react';
import { HStack } from '@chakra-ui/react';

export default function DashboardSection({
  children,
}: {
  children: ReactElement | ReactElement[];
}) {
  return (
    <HStack width="100%" my="6" gap="4" pb="4" overflow={'auto'}>
      {children}
    </HStack>
  );
}

