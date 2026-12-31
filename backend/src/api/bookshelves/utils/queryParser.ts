import { BookshelfQueryDto } from '../dto/bookshelves.dto';

type BookshelfInclude = {
  owner:
    | boolean
    | {
        select: {
          id: boolean;
          firstName: boolean;
          lastName: boolean;
          profileImgUrl: boolean;
          expression: boolean;
          sub: boolean;
        };
      };
  userForks: boolean;
  books: boolean | { select: { book: boolean } };
  _count: boolean | { select: { userForks: boolean; books: boolean } };
};

function parseBookshelfQueryString(queryString: BookshelfQueryDto) {
  const { books, owner, userForks, _count } = queryString;
  const page = Math.max(1, Number(queryString.page) || 1);
  const take = Math.min(100, Math.max(1, Number(queryString.take) || 25));

  const skip = (page - 1) * take;

  const include: BookshelfInclude = {
    owner: false,
    userForks: false,
    _count: false,
    books: false,
  };

  if (books === true) {
    include.books = {
      select: {
        book: true,
      },
    };
  }

  if (owner === true) {
    include.owner = {
      select: {
        id: true,
        firstName: true,
        lastName: true,
        profileImgUrl: true,
        expression: true,
        sub: true,
      },
    };
  }

  if (userForks === true) {
    include.userForks = true;
  }

  if (_count === true) {
    include._count = {
      select: {
        userForks: true,
        books: true,
      },
    };
  }

  return {
    take,
    include,
    skip,
  };
}

export { parseBookshelfQueryString };

