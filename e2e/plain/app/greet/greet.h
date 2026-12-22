#ifndef APP_GREET_GREET_H_
#define APP_GREET_GREET_H_

#ifdef GREET_BUILD
#define GREET_API __declspec(dllexport)
#else
#define GREET_API __declspec(dllimport)
#endif

GREET_API const char *greet_line(void);

#endif
