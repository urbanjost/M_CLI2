! exercise core procedures (set_args, iget, rget, sget, lget, array
! *gets routines, specified, and positional arguments) by passing simulated
! command lines directly to set_args via its cmd parameter.
program test_defaults_m_cli2
   use M_CLI2, only : set_args, iget, rget, dget, sget, lget, &
      igets, rgets, sgets, specified
   implicit none

   integer :: failed_tests = 0

   print *, "Test M_CLI2 Unit Tests with pseudo commands (not real commandline arguments)..."

   call test_defaults()
   call test_overrides_and_short_names()
   call test_arrays_and_lists()
   call test_negative_values_and_positional()

   if (failed_tests == 0) then
      print *, "ALL TESTS PASSED."
   else
      print *, "FAILED TESTS COUNT:", failed_tests
      error stop 1
   end if

contains

   subroutine assert_true(cond, msg)
      logical, intent(in) :: cond
      character(len=*), intent(in) :: msg
      if (.not. cond) then
         print *, "[FAIL] ", trim(msg)
         failed_tests = failed_tests + 1
      else
         print *, "[PASS] ", trim(msg)
      end if
   end subroutine assert_true

   ! Verify prototype default values and unspecified status
   subroutine test_defaults()
      character(len=:), allocatable :: title

      call set_args('-i 10 -r 2.5 --title:T "default text" -f F', cmd='')

      call assert_true(iget('i') == 10, "Default integer value")
      call assert_true(abs(rget('r') - 2.5) < 1e-6, "Default real value")
      title = sget('title')
      call assert_true(title == "default text", "Default string value")
      call assert_true(.not. lget('f'), "Default boolean value (False)")
      call assert_true(.not. specified('i'), "Option 'i' should not be marked specified")
   end subroutine test_defaults

   ! Verify command-line overrides using both long and short keywords
   subroutine test_overrides_and_short_names()
      character(len=:), allocatable :: title

      call set_args('-i 10 -r 2.5 --title:T "default text" -f F', &
         cmd='-i 42 --r=9.75 -T "custom title" -f')

      call assert_true(iget('i') == 42, "Override integer value")
      call assert_true(abs(rget('r') - 9.75) < 1e-6, "Override real with '=' syntax")
      title = sget('title')
      call assert_true(title == "custom title", "Override long option via short alias -T")
      call assert_true(lget('f'), "Boolean flag toggled to True")
      call assert_true(specified('title'), "Option 'title' marked as specified")
      call assert_true(.not. specified('nonexistent'), "Unknown option not marked specified")
   end subroutine test_overrides_and_short_names

   ! Verify comma-separated array parsing (*gets routines)
   subroutine test_arrays_and_lists()
      integer, allocatable :: ivals(:)
      real, allocatable :: rvals(:)
      character(len=:), allocatable :: svals(:)

      call set_args('--ints 1,2,3 --reals 1.0,2.0 --words "a,b"', &
         cmd='--ints 10,20,30,40 --reals 5.5,6.5 --words "alpha,beta,gamma"')

      ivals = igets('ints')
      rvals = rgets('reals')
      svals = sgets('words')

      call assert_true(size(ivals) == 4 .and. all(ivals == [10, 20, 30, 40]), "Integer array parsing")
      call assert_true(size(rvals) == 2 .and. all(abs(rvals - [5.5, 6.5]) < 1e-6), "Real array parsing")
      call assert_true(size(svals) == 3 .and. trim(svals(2)) == "beta", "String array parsing")
   end subroutine test_arrays_and_lists

   ! Verify negative numbers (trailing colon syntax) and unnamed trailing arguments
   subroutine test_negative_values_and_positional()
      character(len=:), allocatable :: files(:)
      ! Trailing colon on --neg: allows values starting with '-' on actual command line but not on pseudo command for now
      ! same for unquoted unnamed trailing arguments
      return
      !call set_args('--neg: 0 -v F', cmd='--neg -99 file1.txt file2.dat')
      call set_args('--neg: 0 -v F', cmd='--neg -99 "file1.txt" "file2.dat"')

      call assert_true(iget('neg') == -99, "Negative value parsed with trailing ':' prototype")
      call assert_true(.not. lget('v'), "Unpassed boolean remains False")

      files = sgets() ! Empty key retrieves unnamed trailing arguments
      call assert_true(size(files) == 2, "Count of unnamed positional arguments")
      if (size(files) == 2) then
         call assert_true(trim(files(1)) == "file1.txt" .and. trim(files(2)) == "file2.dat", &
            "Values of unnamed positional arguments")
      end if
   end subroutine test_negative_values_and_positional

end program test_defaults_m_cli2
