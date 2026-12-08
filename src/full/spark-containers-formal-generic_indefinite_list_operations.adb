--
--  Copyright (C) 2026, Free Software Foundation, Inc.
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
--

pragma Ada_2022;

with Ada.Unchecked_Deallocation;

package body SPARK.Containers.Formal.Generic_Indefinite_List_Operations
with SPARK_Mode
is

   ----------------
   -- Copy_Nodes --
   ----------------

   procedure Copy_Nodes
     (Target : in out Node_Array; Source : Node_Array; Free : Count_Type'Base)
   is
   begin
      for I in Source'Range loop
         if Free >= 0 or else I <= -(Free + 1) then
            Target (I).Links.Prev := Source (I).Links.Prev;
            Target (I).Links.Next := Source (I).Links.Next;
            if Source (I).Links.Prev /= -1 then
               Target (I).Element :=
                 Copies.Create_Copy (Constant_Access (Source (I).Element).all);
            end if;
         end if;

         pragma
           Loop_Invariant
             (Static =>
                (for all J in Target'First .. I =>
                   (if Free >= 0 or else J <= -(Free + 1)
                    then
                      Target (J).Links.Prev'Initialized
                      and then Target (J).Links.Next'Initialized
                      and then Target (J).Links.Prev = Source (J).Links.Prev
                      and then
                        Target (J).Links.Next = Source (J).Links.Next)));
         pragma
           Loop_Invariant
             (Static =>
                (for all J in Target'Range =>
                   (if J <= I
                      and then (Free >= 0 or else J <= -(Free + 1))
                      and then Source (J).Links.Prev /= -1
                    then Is_Initialized (Target (J).Element)
                    else Cells.Is_Reclaimed (Target (J).Element))));
      end loop;
   end Copy_Nodes;

   --------------
   -- Exchange --
   --------------

   procedure Exchange (Nodes : in out Node_Array; I, J : Count_Type) is
      Tmp : Cells.Pointer;
   begin
      Cells.Move (Nodes (I).Element, Tmp);
      Node_Operations.Relocate_Element (Nodes, J, I);
      Cells.Move (Tmp, Nodes (J).Element);
   end Exchange;

   ----------
   -- Fill --
   ----------

   procedure Fill (H : out Cells.Pointer; Item : Element_Type) is
   begin
      H := Copies.Create_Copy (Item);
   end Fill;

   ------------------
   -- New_Capacity --
   ------------------

   function New_Capacity (Capacity, Size : Count_Type) return Count_Type is
      Result : Count_Type := (if Capacity = 0 then 100 else Capacity);
   begin
      while Result < Size loop
         pragma Loop_Invariant (Static => Result >= Capacity);
         pragma Loop_Invariant (Static => Result > 0);
         pragma
           Loop_Variant (Static => (Decreases => Count_Type'Last - Result));
         Result :=
           (if Result > Count_Type'Last / 2
            then Count_Type'Last
            else Count_Type'Max (100, 2 * Result));
      end loop;
      return Count_Type'Max (100, Result);
   end New_Capacity;

   ---------------------
   -- Node_Operations --
   ---------------------

   package body Node_Operations
   with SPARK_Mode => Off
   is
      ----------------
      -- Ghost_Copy --
      ----------------

      function Ghost_Copy (Nodes : Node_Array) return Node_Array is
      begin
         return Nodes;
      end Ghost_Copy;

      ----------
      -- Move --
      ----------

      procedure Move (Source : in out Node_Array; Target : in out Node_Array)
      is
         pragma Unmodified (Source);
         --  Poisoning is a model effect; the source bits are preserved.
      begin
         Target := Source;
      end Move;

      ----------------------
      -- Relocate_Element --
      ----------------------

      procedure Relocate_Element
        (Nodes : in out Node_Array; Source, Target : Count_Type) is
      begin
         Nodes (Target).Element := Nodes (Source).Element;
      end Relocate_Element;
   end Node_Operations;

   ------------
   -- Resize --
   ------------

   procedure Resize
     (Nodes : in out Node_Array_Access;
      Free  : in out Count_Type'Base;
      Size  : Count_Type)
   is
      procedure Free_Nodes is new
        Ada.Unchecked_Deallocation (Node_Array, Node_Array_Access);

      Capacity  : constant Count_Type :=
        (if Nodes = null then 0 else Nodes'Length);
      New_Size  : constant Count_Type := New_Capacity (Capacity, Size);
      --  Allocate links and holders together before transferring ownership.
      New_Nodes : constant Node_Array_Access :=
        new Node_Array'
          (1 .. New_Size => (Links => (Prev => -1, Next => 0), Element => <>));
   begin
      if Nodes /= null then
         Node_Operations.Move (Nodes.all, New_Nodes (1 .. Capacity));

         if Free >= 0 then
            for I in Capacity + 1 .. New_Size loop
               New_Nodes (I).Links.Prev := -1;
               New_Nodes (I).Links.Next :=
                 (if I = New_Size then Free else I + 1);
               pragma
                 Loop_Invariant
                   (Static =>
                      (for all J in Capacity + 1 .. I =>
                         New_Nodes (J).Links.Prev'Initialized
                         and then New_Nodes (J).Links.Next'Initialized
                         and then New_Nodes (J).Links.Prev = -1
                         and then
                           New_Nodes (J).Links.Next
                           = (if J = New_Size then Free else J + 1)));
            end loop;
            Free := Capacity + 1;
         end if;

         Free_Nodes (Nodes);
      end if;
      Nodes := New_Nodes;
   end Resize;

end SPARK.Containers.Formal.Generic_Indefinite_List_Operations;
