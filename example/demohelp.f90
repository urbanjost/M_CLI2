program demohelp
!!  @(#) using the convenience functions
use M_CLI2, only : set_args, set_mode, rget
implicit none
real :: x,  y,  z
character(len=:),allocatable :: help_text(:)

   print *,'demohelp: testing .help lines'

help_text=[character(len=80) :: &
' NAME                                                                    ', &
'    demohelp                                                             ', &
' DESCRIPTION                                                             ', &
' This text should                                                        ', &
' be where it is                                                          ', &
' .help label="a" type="file"                                             ', &
' This should be here as well                                             ', &
""] 
!   call tryit()

help_text=[character(len=80) :: &
' NAME                                                                    ', &
'    demohelp                                                             ', &
' DESCRIPTION                                                             ', &
' This text should                                                        ', &
' be where it is                                                          ', &
' .help label="a" type="file" &                                           ', &
' description="and this is the description"                               ', &
' This should be here as well                                             ', &
""] 
!   call tryit()

help_text=[character(len=80) :: &
' NAME                                                                    ', &
'    demohelp                                                             ', &
' DESCRIPTION                                                             ', &
'   This text should                                                      ', &
'   be where it is                                                        ', &
'   .help label="a" type="file" &                                         ', &
'   description="and this is the description"&                            ', &
'   "secret"                                                              ', &
' This should be here as well                                             ', &
""] 
   call tryit()

contains
   subroutine tryit()
   call set_args('-x 1.1 -y 2e3 -z -3.9 ',help_text)
   x = rget('x')
   y = rget('y')
   z = rget('z')
!! USE THE VALUES IN YOUR PROGRAM.
   write(*, '(*(g0:,1x))')'x=',x, 'y=',y, 'z=',z, 'SUM=',x+y+z
   end subroutine tryit

end program demohelp
