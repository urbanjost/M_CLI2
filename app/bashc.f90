!> Single & Multi-Subcommand Generator
!
!  Options for programs with subcommands
!
!  * |--subcommands "build run clean"|: Declares the list of subcommands
!    on the root command so |<cmd> <Tab>| completes subcommands and
!    delegates |<cmd> <sub> <Tab>| to |_<cmd>_<sub>_complete|.
!  * |--subcommand <sub> --append|: Emits only the |
!    _<cmd>_<sub>_complete()| function (omitting the top-level |complete
!    -F| registration) so you can append all subcommands into one file.
!
!### Standalone Program:
!
! Reads the exact same stdin format as getargs(1), and writes a complete
! bash(1) completion function to stdout. It automatically uses your
! prototype and ".help" metadata to complete:
!
!  * All |--long| and |-s| short flags (plus built-in |--help|,
!    |--version|, |--usage|, |--post|, |-?|), omitting |hide=T| options.
!
!  * Dropdown values (|choices="a,b,c"|) right after |--option| or |-o|.
!
!  * File paths (|type="file"|), directories (|type="dir"|), or today's
!    ISO date (|type="date"| / |"datetime"|).
!
!  * Positional (|unnamed|) arguments using |.help arg="unnamed"| (|
!    choices|, |type="dir"|, or default filename completion).
!
!### Generating One Completion File for a Multi-Subcommand App
!
!```bash
!OUT="$HOME/.local/share/bash-completion/completions/demo_subcommands"
!
!# 1. Generate the root dispatcher with all subcommands:
!demo_subcommands --help --verbose | \
!   bashc --name demo_subcommands --subcommands "build run clean" > "$OUT"
!
!# 2. Append each subcommand's completion handler into the same file:
!for sub in build run clean; do
!   demo_subcommands "$sub" --help --verbose | \
!      bashc --name demo_subcommands --subcommand "$sub" --append >> "$OUT"
!done
!
!Once sourced (or on a new bash shell), typing
!     demo_subcommands <Tab>
!completes |build run clean|, and typing
!     demo_subcommands build --compiler <Tab>
!completes
!    gfortran ifx flang nvfortran
!-— all from one file.
!
program bashc
   use, intrinsic :: iso_fortran_env, only : stdin => input_unit, stdout => output_unit, stderr => error_unit
   use M_CLI2, only : set_args, sget, lget, specified
   implicit none

   type :: opt_info_t
      character(len=64)  :: name        = ''
      character(len=8)   :: short       = ''
      character(len=1)   :: kind        = 'S' ! 'L', 'N', 'S'
      character(len=256) :: choices     = ''
      character(len=16)  :: widget_hint = ''
      logical            :: hide        = .false.
   end type opt_info_t

   character(len=:), allocatable :: proto_line, help_lines(:), cmd_name, subcmd, subcmds, fn_name
   type(opt_info_t), allocatable :: opts(:)
   type(opt_info_t)              :: unnamed_opt
   logical                       :: append_mode
   integer                       :: ios

   character(len=*), parameter :: help_text(*) = [character(len=80) :: &
      'NAME                                                                            ', &
      '   bashc(1) - Generate a bash(1) completion script from M_CLI2 input            ', &
      '                                                                                ', &
      'SYNOPSIS                                                                        ', &
      '   bashc [--name CMD] [--subcommands "S1 S2"]                                   ', &
      '                      [--subcommand SUB] [--append F] < spec.txt                ', &
      '                                                                                ', &
      'DESCRIPTION                                                                     ', &
      '   Reads the same stdin format as getargs(1):                                   ', &
      '                                                                                ', &
      '        line 1: command prototype                                               ', &
      '        remaining lines: .help directives and help text                         ', &
      '                                                                                ', &
      '   and writes a bash-completion script to stdout.                               ', &
      '                                                                                ', &
      '   Use of the ".help" directives in the help text to provide lists and          ', &
      '   identify argument attributes will create a much more useful completion       ', &
      '   script. See M_tui(3) for the most complete information on the directives     ', &
      '   as well as a description of their purposes.                                  ', &
      '                                                                                ', &
      '   Advanced multi-subcommand tools can combine info into a single completion    ', &
      '   file by generating the root dispatcher with --subcommands and appending each ', &
      '   subcommand with --subcommand SUB --append.                                   ', &
      '                                                                                ', &
      'OPTIONS                                                                         ', &
      '   --name, -n CMD            Command name for "complete -F" (inferred from NAME ', &
      '                             section in help if present if omitted).            ', &
      '   --subcommands, -S LIST    Space- or comma-separated subcommands for root.    ', &
      '   --subcommand, -s SUB      Generate handler for subcommand SUB.               ', &
      '   --append, -a              Omit top-level "complete -F" line when appending   ', &
      '                             subcommands to an existing completion file.        ', &
      'EXAMPLE                                                                         ', &
      '                                                                                ', &
      ' # Given command created with M_CLI2(3)/M_TUI2(3) or getargs(1) create          ', &
      ' # completion file                                                              ', &
      ' uni --help --verbose|bashc |tee $HOME/.local/share/bash-completion/uni         ', &
      '                                                                                ', &
      ' # input file in same format as getargs(1):                                     ', &
      ' bashc <<\EOF                                                                   ', &
      ' pm -x 10 -y 20 -l T --title:t "The Point of the Matter" -d "."                 ', &
      ' .help x label="X" description="X coordinate"                                   ', &
      '    detailed description of                                                     ', &
      '    the x argument.                                                             ', &
      ' .help y label="Y" description="Y coordinate"                                   ', &
      ' .help l label="l" description="switch"                                         ', &
      ' .help title label="title" description="Title"                                  ', &
      ' EOF                                                                            ', &
      ' ' ]

   call set_args('--name:n " " --subcommands:S " " --subcommand:s " " --append:a F', help_text=help_text)

   ios = getline(proto_line, lun=stdin)
   if (ios /= 0 .or. len_trim(proto_line) == 0) then
      write(stderr, '(A)') '<ERROR>*bashc* missing command prototype on line 1 of stdin'
      stop 1
   end if

   call read_all_lines(stdin, help_lines)
   call parse_prototype(proto_line, opts)
   unnamed_opt%name = 'unnamed'
   call apply_dot_help(help_lines, opts, unnamed_opt)

   if (specified('name') .and. len_trim(sget('name')) > 0) then
      cmd_name = trim(adjustl(sget('name')))
   else
      cmd_name = infer_cmd_name(help_lines)
   end if
   subcmd      = trim(adjustl(sget('subcommand')))
   subcmds     = csv_to_words(sget('subcommands'))
   append_mode = lget('append')

   fn_name = '_' // sanitize_ident(cmd_name)
   if (len(subcmd) > 0) fn_name = fn_name // '_' // sanitize_ident(subcmd)
   fn_name = fn_name // '_complete'

   call emit_bash_script(stdout, cmd_name, subcmd, subcmds, fn_name, append_mode, opts, unnamed_opt)

contains

   subroutine parse_prototype(line, opt_arr)
      character(len=*), intent(in)               :: line
      type(opt_info_t), allocatable, intent(out) :: opt_arr(:)
      character(len=:), allocatable              :: toks(:), tok, kname, vstr
      integer                                    :: i, n, cnt, cpos, klen

      call tokenize_proto(line, toks)
      n = size(toks)
      cnt = 0
      i = 1
      do while (i <= n)
         tok = trim(toks(i))
         if (tok == '--') exit
         if (len(tok) >= 2 .and. tok(1:1) == '-' .and. index('0123456789.', tok(2:2)) == 0) then
            cnt = cnt + 1
            i = i + 2
         else
            i = i + 1
         end if
      end do

      allocate(opt_arr(cnt))
      cnt = 0
      i = 1
      do while (i <= n)
         tok = trim(toks(i))
         if (tok == '--') exit
         if (len(tok) >= 2 .and. tok(1:1) == '-' .and. index('0123456789.', tok(2:2)) == 0) then
            cnt = cnt + 1
            if (tok(1:2) == '--') then
               kname = tok(3:)
            else
               kname = tok(2:)
            end if
            klen = len(kname)
            if (klen >= 3) then
               if (kname(klen-1:klen) == '::') kname = kname(1:klen-2)
            end if
            cpos = index(kname, ':')
            if (cpos > 0) then
               opt_arr(cnt)%name  = kname(:cpos-1)
               opt_arr(cnt)%short = kname(cpos+1:)
            else
               opt_arr(cnt)%name  = kname
               if (len_trim(kname) == 1) opt_arr(cnt)%short = trim(kname)
            end if

            vstr = ''
            if (i + 1 <= n) vstr = trim(adjustl(toks(i + 1)))
            if (len(vstr) >= 2 .and. vstr(1:1) == '"') then
               opt_arr(cnt)%kind = 'S'
            else if (vstr == 'T' .or. vstr == 'F' .or. vstr == 't' .or. vstr == 'f') then
               opt_arr(cnt)%kind = 'L'
            else
               opt_arr(cnt)%kind = 'N'
            end if
            i = i + 2
         else
            i = i + 1
         end if
      end do
   end subroutine parse_prototype

   subroutine apply_dot_help(lines, opt_arr, pos_opt)
      character(len=*), intent(in)      :: lines(:)
      type(opt_info_t), intent(inout)   :: opt_arr(:)
      type(opt_info_t), intent(inout)   :: pos_opt
      character(len=:), allocatable     :: joined(:), line, rest, nml_str
      integer                           :: i, m, ios, sp

      character(len=64)  :: arg, label
      character(len=128) :: description
      character(len=256) :: choices
      character(len=16)  :: type
      integer            :: order
      logical            :: hide, secret, readonly
      namelist /help_nml/ arg, label, description, choices, order, hide, secret, readonly, type

      call join_continued_help(lines, joined)
      do i = 1, size(joined)
         line = adjustl(joined(i))
         if (index(line, '.help') /= 1) cycle
         arg = ''; label = ''; description = ''; choices = ''; type = ''
         order = -1; hide = .false.; secret = .false.; readonly = .false.

         rest = adjustl(line(6:))
         if (len(rest) > 0) then
            if (rest(1:1) == ',') rest = adjustl(rest(2:))
         end if
         if (len_trim(rest) == 0) cycle

         if (index(rest, 'arg=') == 0 .and. index(rest, 'ARG=') == 0) then
            sp = scan(rest, ' ,')
            if (sp == 0) then
               nml_str = '&help_nml arg="' // trim(rest) // '" /'
            else
               nml_str = '&help_nml arg="' // rest(1:sp-1) // '" ' // trim(rest(sp+1:)) // ' /'
            end if
         else
            nml_str = '&help_nml ' // trim(rest) // ' /'
         end if

         read(nml_str, nml=help_nml, iostat=ios)
         if (ios /= 0 .or. len_trim(arg) == 0) cycle

         if (trim(arg) == 'unnamed') then
            if (len_trim(choices) > 0) pos_opt%choices     = trim(choices)
            if (len_trim(type) > 0)    pos_opt%widget_hint = trim(type)
            pos_opt%hide = hide
         else
            do m = 1, size(opt_arr)
               if (trim(opt_arr(m)%name) == trim(arg)) then
                  if (len_trim(choices) > 0) opt_arr(m)%choices     = trim(choices)
                  if (len_trim(type) > 0)    opt_arr(m)%widget_hint = trim(type)
                  opt_arr(m)%hide = hide
               end if
            end do
         end if
      end do
   end subroutine apply_dot_help

   subroutine emit_bash_script(u, cmd, sub, subs, fn, is_append, opt_arr, pos_opt)
      integer, intent(in)           :: u
      character(len=*), intent(in)  :: cmd, sub, subs, fn
      logical, intent(in)           :: is_append
      type(opt_info_t), intent(in)  :: opt_arr(:)
      type(opt_info_t), intent(in)  :: pos_opt
      character(len=:), allocatable :: flag_words, pat, wlist, prefix_id, val_flags
      integer                       :: i

      prefix_id  = '_' // sanitize_ident(cmd)
      flag_words = '--help -h --version -v --usage -u --post -?'
      val_flags  = ''
      do i = 1, size(opt_arr)
         if (opt_arr(i)%hide) cycle
         if (len_trim(opt_arr(i)%name) > 1) then
            flag_words = flag_words // ' --' // trim(opt_arr(i)%name)
            if (opt_arr(i)%kind /= 'L') val_flags = val_flags // ' --' // trim(opt_arr(i)%name)
         end if
         if (len_trim(opt_arr(i)%short) == 1) then
            flag_words = flag_words // ' -' // trim(opt_arr(i)%short)
            if (opt_arr(i)%kind /= 'L') val_flags = val_flags // ' -' // trim(opt_arr(i)%short)
         end if
      end do

      if (.not. is_append) then
         write(u, '(A)') '# bash completion for ' // trim(cmd) // ' (generated by bashc)'
      else
         write(u, '(A)') ''
         write(u, '(A)') '# subcommand: ' // trim(sub)
      end if

      write(u, '(A)') trim(fn) // '() {'
      write(u, '(A)') '    local cur prev words cword'
      write(u, '(A)') '    if declare -F _init_completion >/dev/null 2>&1; then'
      write(u, '(A)') '        _init_completion -n = || return'
      write(u, '(A)') '    else'
      write(u, '(A)') '        cur="${COMP_WORDS[COMP_CWORD]}"'
      write(u, '(A)') '        prev="${COMP_WORDS[COMP_CWORD-1]}"'
      write(u, '(A)') '    fi'
      write(u, '(A)') ''
! If this is the root function of a multi-subcommand tool, dispatch once a subcommand appears:
      if (len_trim(sub) == 0 .and. len_trim(subs) > 0) then
         write(u, '(A)') ' local i subcmd="" sub_fn="" skip_next=0'
         write(u, '(A)') ' for ((i=1; i<COMP_CWORD; i++)); do'
         write(u, '(A)') ' if ((skip_next)); then skip_next=0; continue; fi'
         write(u, '(A)') ' case "${COMP_WORDS[i]}" in'
         if (len_trim(val_flags) > 0) then
            write(u, '(A)') ' ' // replace_spaces_with_pipes(trim(adjustl(val_flags))) // ')'
            write(u, '(A)') ' skip_next=1 ;;'
         end if
         write(u, '(A)') ' --)'
         write(u, '(A)') ' break ;;'
         write(u, '(A)') ' -*)'
         write(u, '(A)') ' ;;'
         write(u, '(A)') ' *)'
         write(u, '(A)') ' subcmd="${COMP_WORDS[i]}"; break ;;'
         write(u, '(A)') ' esac'
         write(u, '(A)') ' done'
         write(u, '(A)') ' if [[ -n "$subcmd" ]]; then'
         write(u, '(A)') ' sub_fn="' // prefix_id // '_${subcmd//[^a-zA-Z0-9_]/_}_complete"'
         write(u, '(A)') ' if declare -F "$sub_fn" >/dev/null 2>&1; then'
         write(u, '(A)') ' "$sub_fn"'
         write(u, '(A)') ' return $?'
         write(u, '(A)') ' fi'
         write(u, '(A)') ' fi'
         write(u, '(A)') ''
      end if
      write(u, '(A)') ' case "$prev" in'
      do i = 1, size(opt_arr)
         if (opt_arr(i)%hide .or. opt_arr(i)%kind == 'L') cycle
         pat = ''
         if (len_trim(opt_arr(i)%name) > 1) pat = '--' // trim(opt_arr(i)%name)
         if (len_trim(opt_arr(i)%short) == 1) then
            if (len(pat) > 0) then
               pat = pat // '|-' // trim(opt_arr(i)%short)
            else
               pat = '-' // trim(opt_arr(i)%short)
            end if
         end if
         if (len(pat) == 0) cycle
         write(u, '(A)') ' ' // pat // ')'
         if (len_trim(opt_arr(i)%choices) > 0) then
            wlist = csv_to_words(opt_arr(i)%choices)
            write(u, '(A)') ' COMPREPLY=( $(compgen -W "' // wlist // '" -- "$cur") )'
         else if (trim(opt_arr(i)%widget_hint) == 'dir') then
            write(u, '(A)') ' COMPREPLY=( $(compgen -d -- "$cur") )'
         else if (trim(opt_arr(i)%widget_hint) == 'date') then
            write(u, '(A)') ' COMPREPLY=( $(compgen -W "$(date +%F)" -- "$cur") )'
         else if (trim(opt_arr(i)%widget_hint) == 'datetime') then
            write(u, '(A)') ' COMPREPLY=( $(compgen -W "$(date +%FT%T)" -- "$cur") )'
         else
            write(u, '(A)') ' COMPREPLY=( $(compgen -f -- "$cur") )'
         end if
         write(u, '(A)') ' return 0'
         write(u, '(A)') ' ;;'
      end do
      write(u, '(A)') ' esac'
      write(u, '(A)') ''
      write(u, '(A)') ' if [[ "$cur" == -* ]]; then'
      write(u, '(A)') ' COMPREPLY=( $(compgen -W "' // flag_words // '" -- "$cur") )'
      write(u, '(A)') ' return 0'
      write(u, '(A)') ' fi'
      write(u, '(A)') ''
      if (len_trim(sub) == 0 .and. len_trim(subs) > 0) then
         write(u, '(A)') ' COMPREPLY=( $(compgen -W "' // trim(subs) // '" -- "$cur") )'
      else if (len_trim(pos_opt%choices) > 0) then
         wlist = csv_to_words(pos_opt%choices)
         write(u, '(A)') ' COMPREPLY=( $(compgen -W "' // wlist // '" -- "$cur") )'
      else if (trim(pos_opt%widget_hint) == 'dir') then
         write(u, '(A)') ' COMPREPLY=( $(compgen -d -- "$cur") )'
      else
         write(u, '(A)') ' COMPREPLY=( $(compgen -f -- "$cur") )'
      end if
      write(u, '(A)') '}'
      if (.not. is_append) then
         write(u, '(A)') 'complete -o default -F ' // trim(fn) // ' ' // trim(cmd)
      end if
   end subroutine emit_bash_script

   pure function replace_spaces_with_pipes(s) result(out)
      character(len=*), intent(in)  :: s
      character(len=:), allocatable :: out
      integer                       :: i
      out = ''
      do i = 1, len_trim(s)
         if (s(i:i) == ' ') then
            out = out // '|'
         else
            out = out // s(i:i)
         end if
      end do
   end function replace_spaces_with_pipes

   pure function csv_to_words(csv) result(out)
      character(len=*), intent(in)  :: csv
      character(len=:), allocatable :: out
      integer                       :: i
      out = ''
      do i = 1, len_trim(csv)
         if (csv(i:i) == ',') then
            out = out // ' '
         else if (csv(i:i) /= '"' .and. csv(i:i) /= "'") then
            out = out // csv(i:i)
         end if
      end do
      out = trim(adjustl(out))
   end function csv_to_words

   pure function sanitize_ident(s) result(id)
      character(len=*), intent(in)  :: s
      character(len=:), allocatable :: id
      integer                       :: i
      id = ''
      do i = 1, len_trim(s)
         select case (s(i:i))
          case ('a':'z', 'A':'Z', '0':'9', '_')
            id = id // s(i:i)
          case default
            id = id // '_'
         end select
      end do
      if (len(id) == 0) id = 'cmd'
   end function sanitize_ident

   function infer_cmd_name(lines) result(name)
      character(len=*), intent(in)  :: lines(:)
      character(len=:), allocatable :: name, line
      integer                       :: i, sp
      name = 'mycommand'
      do i = 1, size(lines) - 1
         if (trim(adjustl(lines(i))) == 'NAME') then
            line = adjustl(lines(i + 1))
            sp = scan(line, ' (')
            if (sp > 1) name = line(1:sp-1)
            exit
         end if
      end do
   end function infer_cmd_name

   subroutine tokenize_proto(line, arr)
      character(len=*), intent(in)               :: line
      character(len=:), allocatable, intent(out) :: arr(:)
      integer                                    :: i, n, cnt, start_p, max_w
      logical                                    :: in_q
      character(len=512), allocatable            :: tmp(:)
      n = len_trim(line)
      if (n == 0) then
         allocate(character(len=0) :: arr(0)); return
      end if
      allocate(tmp(n))
      cnt = 0; i = 1; max_w = 1
      do while (i <= n)
         do while (i <= n)
            if (line(i:i) /= ' ' .and. line(i:i) /= '=') exit
            i = i + 1
         end do
         if (i > n) exit
         in_q = .false.; start_p = i
         do while (i <= n)
            if (line(i:i) == '"') then
               if (in_q .and. i + 1 <= n) then
                  if (line(i+1:i+1) == '"') then
                     i = i + 2; cycle
                  end if
               end if
               in_q = .not. in_q
            else if (.not. in_q .and. (line(i:i) == ' ' .or. line(i:i) == '=')) then
               exit
            end if
            i = i + 1
         end do
         cnt = cnt + 1
         tmp(cnt) = line(start_p:i-1)
         max_w = max(max_w, len_trim(tmp(cnt)))
      end do
      allocate(character(len=max_w) :: arr(cnt))
      do i = 1, cnt
         arr(i) = trim(tmp(i))
      end do
   end subroutine tokenize_proto

    subroutine join_continued_help(lines, out)
       character(len=*), intent(in)               :: lines(:)
       character(len=:), allocatable, intent(out) :: out(:)
       character(len=:), allocatable              :: acc
       integer                                    :: i, n, L
       logical                                    :: cont

       allocate(character(len=max(1, len(lines)*4)) :: out(size(lines)))
       n = 0; cont = .false.; acc = ''
       do i = 1, size(lines)
          L = len_trim(lines(i))
          if (.not. cont .and. index(adjustl(lines(i)), '.help') == 1) then
             if (L > 0) then
                if (lines(i)(L:L) == '&') then
                   acc = lines(i)(1:L-1); cont = .true.
                else
                   n = n + 1; out(n) = trim(lines(i))
                end if
             else
                n = n + 1; out(n) = ''
             end if
          else if (cont) then
             if (L > 0) then
                if (lines(i)(L:L) == '&') then
                   acc = acc // ' ' // trim(adjustl(lines(i)(1:L-1)))
                else
                   n = n + 1; out(n) = acc // ' ' // trim(adjustl(lines(i)))
                   cont = .false.; acc = ''
                end if
             else
                n = n + 1; out(n) = acc
                cont = .false.; acc = ''
             end if
          end if
       end do
       out = out(1:n)
    end subroutine join_continued_help

   subroutine read_all_lines(lun, lines)
      integer, intent(in)                        :: lun
      character(len=:), allocatable, intent(out) :: lines(:)
      character(len=:), allocatable              :: line, tmp(:)
      integer                                    :: n, cap, max_w, ios
      cap = 32; n = 0; max_w = 1
      allocate(character(len=max_w) :: lines(cap))
      do
         ios = getline(line, lun=lun)
         if (ios /= 0 .and. len(line) == 0) exit
         n = n + 1
         if (len(line) > max_w .or. n > cap) then
            if (n > cap) cap = cap * 2
            max_w = max(max_w, len(line))
            allocate(character(len=max_w) :: tmp(cap))
            tmp(1:n-1) = lines(1:n-1)
            call move_alloc(tmp, lines)
         end if
         lines(n) = line
         if (ios /= 0) exit
      end do
      if (n == 0) then
         deallocate(lines); allocate(character(len=0) :: lines(0))
      else
         lines = lines(1:n)
      end if
   end subroutine read_all_lines

   function getline(line, lun) result(ier)
      character(len=:), allocatable, intent(out) :: line
      integer, intent(in)                        :: lun
      integer                                    :: ier, isize
      character(len=1024)                        :: buf
      line = ''
      do
         read(lun, pad='yes', iostat=ier, fmt='(A)', advance='no', size=isize) buf
         if (isize > 0) line = line // buf(:isize)
         if (is_iostat_eor(ier)) then
            ier = 0; exit
         else if (is_iostat_end(ier)) then
            if (len(line) > 0) ier = 0
            exit
         else if (ier /= 0) then
            exit
         end if
      end do
   end function getline

end program bashc
