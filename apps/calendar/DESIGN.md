# Calendar visual direction
## Anchors
Apple Calendar for macOS Tahoe: white/light-gray calendar canvas, faint grid, red today marker, gray sidebar containing checkable calendars and a miniature month. Dark appearance follows Apple's dark year-view reference. Original glyphs and original Apple launcher icon, no app-drawn window traffic lights.
## Physical context and color
Ury schedules events at his PC in daytime and evening, so provide Light, Dark and Auto. Restrained palette: neutral surfaces, red date/navigation accents and user-calendar event colors.
## Structure
1160x760 starting window, 192px sidebar, 44px toolbar; day/week/month/year segmented view selector, Today between navigation chevrons, search. Month label at upper left above seven day columns. Weeks are separated by thin horizontal rules. Date numbers align to upper right; events are compact text rows or filled all-day bands. Year view has 12 miniature months with red month titles. Week/day view uses a 24-hour vertical time grid and an all-day row.
## Interaction
Click selects a date; double click creates an event. Event detail popover groups title/location, dates/repetition and notes into rounded neutral surfaces, following the official Info reference. Existing events show a compact date/repetition summary; clicking it expands the editable date fields. New events start expanded. The compact calendar-color selector retains named calendar choices. It edits title, location, calendar, start/end, all-day, repeat and notes. Calendars can be toggled, named and colored. Local event storage, no cloud credentials. Short opacity transitions, reduced-motion option; loading uses a skeleton or quiet disabled state.
## Type
Use existing Theme.fontFamily. SF Pro is installed on the current desktop, never bundled. Tests register the same font directory explicitly. Preserve the original hierarchy rather than changing the design system.
