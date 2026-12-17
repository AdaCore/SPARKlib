--
--  Copyright (C) 2026, Free Software Foundation, Inc.
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
--

pragma Ada_2022;

with SPARK.Containers.Types; use SPARK.Containers.Types;
with SPARK.Containers.Formal.Generic_List_Operations;
with SPARK.Containers.Formal.Generic_List_Storage;
with SPARK.Pointers.Poisoned.Pointers;

private generic
   type Element_Type (<>) is private;
   with function "=" (Left, Right : Element_Type) return Boolean is <>;
   with package Cells is new
     SPARK.Pointers.Poisoned.Pointers (Object => Element_Type, others => <>);
   with package Storage is new Generic_List_Storage (Cells.Pointer);
package SPARK.Containers.Formal.Generic_Indefinite_List_Operations
with SPARK_Mode, Always_Terminates is
   pragma Unevaluated_Use_Of_Old (Allow);
   use Storage;
   use Storage.Structural_Model;
   use type Cells.Pointer;

   type Node_Array_Access is access Node_Array;

   function Is_Initialized (H : Cells.Pointer) return Boolean
   is (not Cells.Is_Poisoned (H) and then H /= Cells.Null_Pointer)
   with Ghost => Static, Global => null;

   function Constant_Access
     (H : aliased Cells.Pointer) return not null access constant Element_Type
   is (Cells.Constant_Reference (H))
   with Global => null, Pre => (Static => Is_Initialized (H)), Inline;

   procedure Fill (H : out Cells.Pointer; Item : Element_Type)
   with Global => null, Post => (Static => Is_Initialized (H)), Inline;

   procedure Copy_Nodes
     (Target : in out Node_Array; Source : Node_Array; Free : Count_Type'Base)
   with
     Global => null,
     Pre    =>
       (Static =>
          Valid_Links (Source, Free)
          and then Target'First = Source'First
          and then Target'Last = Source'Last
          and then (for all N of Target => Cells.Is_Reclaimed (N.Element))
          and then
            (for all I in Source'Range =>
               (if (Free >= 0 or else I <= -(Free + 1))
                  and then Source (I).Links.Prev /= -1
                then Is_Initialized (Source (I).Element)
                else Cells.Is_Reclaimed (Source (I).Element)))),
     Post   =>
       (Static =>
          Valid_Links (Target, Free)
          and then Logical_Equal (Memory (Target, Free), Memory (Source, Free))
          and then
            (for all I in Target'Range =>
               (if (Free >= 0 or else I <= -(Free + 1))
                  and then Target (I).Links.Prev /= -1
                then Is_Initialized (Target (I).Element)
                else Cells.Is_Reclaimed (Target (I).Element))));

   procedure Exchange (Nodes : in out Node_Array; I, J : Count_Type)
   with
     Global   => null,
     Modifies => (Nodes (I).Element, Nodes (J).Element),
     Pre      =>
       (Static =>
          I in Nodes'Range
          and then J in Nodes'Range
          and then I /= J
          and then Is_Initialized (Nodes (I).Element)
          and then Is_Initialized (Nodes (J).Element)),
     Post     =>
       (Static =>
          Is_Initialized (Nodes (I).Element)
          and then Is_Initialized (Nodes (J).Element)),
     Inline;

   package Node_Operations is
      --  Ownership transfers for the combined node representation. Links are
      --  copied by bulk moves and preserved by element relocation. The bodies
      --  use raw assignments, whose ownership effects are specified here.

      function Logical_Equal (X, Y : Links_Type) return Boolean
      with
        Import,
        Ghost    => Static,
        Global   => null,
        Annotate => (GNATprove, Logical_Equal);

      function Logical_Equal (X, Y : Node_Array) return Boolean
      with
        Import,
        Ghost    => Static,
        Global   => null,
        Annotate => (GNATprove, Logical_Equal);

      function Ghost_Copy (Nodes : Node_Array) return Node_Array
      with
        Ghost    => Static,
        Global   => null,
        Post     => Logical_Equal (Ghost_Copy'Result, Nodes),
        Annotate => (GNATprove, Inline_For_Proof);

      procedure Move (Source : in out Node_Array; Target : in out Node_Array)
      with
        Global => null,
        Pre    =>
          (Static =>
             Source'Length = Target'Length
             and then (for all N of Target => Cells.Is_Reclaimed (N.Element))),
        Post   =>
          (Static =>
             (for all I in Source'Range =>
                Logical_Equal
                  (Source (I).Links, Ghost_Copy (Source)'Old (I).Links)
                and then
                  (if Ghost_Copy (Source)'Old (I).Element = Cells.Null_Pointer
                   then Source (I).Element = Cells.Null_Pointer
                   else Cells.Is_Poisoned (Source (I).Element)))
             and then
               (for all I in Target'Range =>
                  Cells.Extensional_Eq
                    (Target (I).Element,
                     Ghost_Copy (Source)'Old
                       (Source'First + (I - Target'First))
                       .Element)
                  and then
                    Logical_Equal
                      (Target (I).Links,
                       Ghost_Copy (Source)'Old
                         (Source'First + (I - Target'First))
                         .Links))
             and then
               (for all I in Source'Range =>
                  Cells.Extensional_Eq
                    (Ghost_Copy (Source)'Old (I).Element,
                     Target (Target'First + (I - Source'First)).Element)));

      procedure Relocate_Element
        (Nodes : in out Node_Array; Source, Target : Count_Type)
      with
        Global   => null,
        Modifies => (Nodes (Source).Element, Nodes (Target).Element),
        Pre      =>
          (Static =>
             Source in Nodes'Range
             and then Target in Nodes'Range
             and then
               (Source = Target
                or else Cells.Is_Reclaimed (Nodes (Target).Element))),
        Post     =>
          (Static =>
             Cells.Extensional_Eq
               (Nodes (Target).Element,
                Ghost_Copy (Nodes)'Old (Source).Element)
             and then
               (if Source /= Target
                then
                  (if Ghost_Copy (Nodes)'Old (Source).Element
                     = Cells.Null_Pointer
                   then Nodes (Source).Element = Cells.Null_Pointer
                   else Cells.Is_Poisoned (Nodes (Source).Element))));
   end Node_Operations;

   package Ops is new
     Generic_List_Operations
       (Element_Type    => Element_Type,
        "="             => "=",
        Holder_Type     => Cells.Pointer,
        Storage         => Storage,
        Ghost_Copy      => Node_Operations.Ghost_Copy,
        Is_Initialized  => Is_Initialized,
        Is_Reclaimed    => Cells.Is_Reclaimed,
        Constant_Access => Constant_Access,
        Fill            => Fill,
        Move_Element    => Cells.Move,
        Reclaim         => Cells.Reclaim,
        Copy_Nodes      => Copy_Nodes,
        Exchange        => Exchange);

   function New_Capacity (Capacity, Size : Count_Type) return Count_Type
   with
     Global => null,
     Post   =>
       (Static =>
          New_Capacity'Result >= Capacity
          and then New_Capacity'Result >= Size
          and then New_Capacity'Result >= 100);
   --  Grow by doubling, with a minimum of 100 cells and saturation at the
   --  maximum count, until the requested size fits.

   procedure Resize
     (Nodes : in out Node_Array_Access;
      Free  : in out Count_Type'Base;
      Size  : Count_Type)
   with
     Global => null,
     Pre    =>
       (Static =>
          (if Nodes = null
           then Free = -1 and then Size > 0
           else
             Valid_Links (Nodes.all, Free)
             and then Ops.Valid_Elements (Nodes.all, Free)
             and then Size > Nodes'Last)),
     Post   =>
       (Static =>
          Nodes /= null
          and then Nodes'First = 1
          and then Nodes'Last >= Size
          and then Valid_Links (Nodes.all, Free)
          and then Ops.Valid_Elements (Nodes.all, Free));
   --  Preserve node indices and move owning holders to a larger node array.
   --  Newly exposed cells join an explicit free chain when needed.

private
   package Copies is new Cells.Copy_Operations;
end SPARK.Containers.Formal.Generic_Indefinite_List_Operations;
