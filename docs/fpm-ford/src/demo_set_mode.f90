program demo_set_mode
   use M_CLI2,  only : set_args, lget, set_mode, sget
   implicit none
   character(len=*),parameter :: all='(*(g0))'
   logical                    :: boolean
   !
   ! enable use of response files
   call set_mode('response_file')
   !
   ! Any dash in a keyword is treated as an underscore
   call set_mode('underdash')
   !
   ! The case of long keywords are ignored.
   ! Values and short names remain case-sensitive
   call set_mode('ignorelongcase')
   ! The case of short and long keywords are ignored
   call set_mode('ignoreallcase')
   !
   ! short single-character boolean keys may be bundled
   ! but it is required that a single dash is used for
   ! short keys and a double dash for long keywords.
   call set_mode('strict')
   !
   call set_args('--switch_X:X F --switch-Y:Y F --ox:O F -t F -z F -s F')
   !
   ! show the results

   boolean=lget('switch_X'); print all,'--switch_X or -X ... ',boolean
   boolean=lget('switch_Y'); print all,'--switch_Y or -Y ... ',boolean
   boolean=lget('ox')      ; print all,'--ox or -O       ... ',boolean
   boolean=lget('o')       ; print all,'-o               ... ',boolean
   boolean=lget('z')       ; print all,'-z               ... ',boolean
   boolean=lget('t')       ; print all,'-t               ... ',boolean
end program demo_set_mode
